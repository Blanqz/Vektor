#include "../jit_cache_lock.h"
#include "jit_normal.h"

#include <stdlib.h>
#include <string.h>
#if !defined(_WIN32)
#include <sys/mman.h>
#endif

#if defined(_WIN32)
#include <windows.h>
#endif

typedef struct {
    void *code;
    size_t size;
} JitStoreCodeNormal;

static int normal_store_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    JitStoreCodeNormal *c = handle;
    JitEntry entry = (JitEntry)(void *)c->code;
    JitCtx jctx = {ctx[0], ctx[1], ctx[2], NULL, NULL, NULL, NULL};
    return entry(regs, out, &jctx);
}

static void normal_store_release(void *handle)
{
    JitStoreCodeNormal *c = handle;
    if (c->code) {
#ifdef _WIN32
        VirtualFree(c->code, 0, MEM_RELEASE);
#else
        munmap(c->code, c->size);
#endif
    }
    free(c);
}

#if defined(__x86_64__) && (defined(__linux__) || defined(_WIN32) || defined(__APPLE__) || defined(__FreeBSD__) || defined(__OpenBSD__) || defined(__NetBSD__) || defined(__DragonFly__))
#   define JIT_SUPPORTED 1
#   ifdef _WIN32
#     include <windows.h>
#   else
#     include <sys/mman.h>
#     include <unistd.h>
#   endif
#elif defined(__aarch64__) || defined(__arm__) || defined(__riscv)
#   define JIT_SUPPORTED 0  
#else
#   define JIT_SUPPORTED 0
#endif

#if defined(__x86_64__)


typedef struct {
    uint8_t *data;
    size_t   len, cap;
    int      failed;
} Buf;

static void buf_byte(Buf *b, uint8_t v)
{
    if (b->len == b->cap) {
        size_t   nc = b->cap ? b->cap * 2 : 256;
        uint8_t *p  = realloc(b->data, nc);
        if (!p) {
            b->failed = 1;
            return;
        }
        b->data = p;
        b->cap  = nc;
    }
    b->data[b->len++] = v;
}

static void buf_u32(Buf *b, uint32_t v)
{
    for (int i = 0; i < 4; i++) {
        buf_byte(b, (uint8_t)(v >> (8 * i)));
    }
}

static void buf_u64(Buf *b, uint64_t v)
{
    for (int i = 0; i < 8; i++) {
        buf_byte(b, (uint8_t)(v >> (8 * i)));
    }
}

#define EMIT(b, ...)                              \
    do {                                          \
        const uint8_t _c[] = {__VA_ARGS__};       \
        for (size_t _i = 0; _i < sizeof _c; _i++) \
            buf_byte(b, _c[_i]);                  \
    } while (0)

static void ld_rax(Buf *b, int reg)
{
    EMIT(b, 0x48, 0x8B, 0x87);
    buf_u32(b, (uint32_t)reg * 8u);
}

static void ld_rcx(Buf *b, int reg)
{
    EMIT(b, 0x48, 0x8B, 0x8F);
    buf_u32(b, (uint32_t)reg * 8u);
}

static void st_rax(Buf *b, int reg)
{
    EMIT(b, 0x48, 0x89, 0x87);
    buf_u32(b, (uint32_t)reg * 8u);
}

typedef struct {
    size_t pos;
    int    is_deopt;

    int index;
} Fixup;

typedef struct {
    Fixup *list;
    int    count;
    int    capacity;
} Fixups;

static int fix_add(Fixups *fx, size_t pos, int is_deopt, int index)
{
    if (fx->count == fx->capacity) {
        return -1;
    }
    fx->list[fx->count].pos      = pos;
    fx->list[fx->count].is_deopt = is_deopt;
    fx->list[fx->count].index    = index;
    fx->count++;
    return 0;
}

static int jcc(Buf *b, Fixups *fx, uint8_t cc2, int is_deopt, int index)
{
    EMIT(b, 0x0F, cc2);
    if (fix_add(fx, b->len, is_deopt, index) != 0) {
        return -1;
    }
    buf_u32(b, 0);
    return 0;
}

static int jmp(Buf *b, Fixups *fx, int index)
{
    EMIT(b, 0xE9);
    if (fix_add(fx, b->len, 0, index) != 0) {
        return -1;
    }
    buf_u32(b, 0);
    return 0;
}

static int guard_int(Buf *b, Fixups *fx, int which, int idx)
{
    if (which == 0) {
        EMIT(b, 0x48, 0x89, 0xC2);
    } else {
        EMIT(b, 0x48, 0x89, 0xCA);
    }
    EMIT(b, 0x48, 0x83, 0xE2, 0x07);
    EMIT(b, 0x48, 0x83, 0xFA, 0x01);
    return jcc(b, fx, 0x85, 2, idx);
}

static void emit_epilogue(Buf *b)
{
    EMIT(b, 0x5B);
#ifdef _WIN32
    EMIT(b, 0x5E);
    EMIT(b, 0x5F);
#endif
    EMIT(b, 0xC3);
}

static void emit_deopt_stub(Buf *b, int index)
{
    EMIT(b, 0x48, 0xC7, 0x06);
    buf_u32(b, (uint32_t)index);
    EMIT(b, 0xB8, 0x01, 0x00, 0x00, 0x00);
    emit_epilogue(b);
}

static int setcc_opcode(JitCmp c)
{
    switch (c) {
        case JCMP_EQ:
            return 0x94;
        case JCMP_NE:
            return 0x95;
        case JCMP_LT:
            return 0x9C;
        case JCMP_LE:
            return 0x9E;
        case JCMP_GT:
            return 0x9F;
        case JCMP_GE:
            return 0x9D;
    }
    return 0x94;
}

static int validate(const JitInstr *code, size_t n)
{
    if (n == 0) {
        return -1;
    }
    for (size_t i = 0; i < n; i++) {
        const JitInstr *in = &code[i];
        switch (in->op) {
            case JOP_CONST:
                if (in->dst < 0) {
                    return -1;
                }
                if (in->imm < JIT_INT_MIN || in->imm > JIT_INT_MAX) {
                    return -1;
                }
                break;
            case JOP_MOVE:
                if (in->dst < 0 || in->src1 < 0) {
                    return -1;
                }
                break;
            case JOP_ADD_INT:
            case JOP_SUB_INT:
            case JOP_MUL_INT:
                if (in->dst < 0 || in->src1 < 0 || in->src2 < 0) {
                    return -1;
                }
                break;
            case JOP_ICMP:
                if (in->dst < 0 || in->src1 < 0 || in->src2 < 0) {
                    return -1;
                }
                if (in->cmp < JCMP_EQ || in->cmp > JCMP_GE) {
                    return -1;
                }
                break;
            case JOP_BR:
                if (in->src1 < 0) {
                    return -1;
                }
                if (in->target < 0 || (size_t)in->target > n) {
                    return -1;
                }
                if (in->has_false && (in->target_f < 0 || (size_t)in->target_f > n)) {
                    return -1;
                }
                break;
            case JOP_JMP:
                if (in->target < 0 || (size_t)in->target > n) {
                    return -1;
                }
                break;
            case JOP_RET:
                if (in->src1 < -1) {
                    return -1;
                }
                break;
            case JOP_LABEL:
            case JOP_SAFEPOINT:
                break;
            case JOP_CONST_BOOL:
            case JOP_CONST_NONE:
                if (in->dst < 0) {
                    return -1;
                }
                break;
            case JOP_DIV_INT:
            case JOP_MOD_INT:
                if (in->dst < 0 || in->src1 < 0 || in->src2 < 0) {
                    return -1;
                }
                break;
            case JOP_CONST_FLOAT:
                if (in->dst < 0) {
                    return -1;
                }
                break;
            case JOP_ADD_FLOAT:
            case JOP_SUB_FLOAT:
            case JOP_MUL_FLOAT:
            case JOP_DIV_FLOAT:
                if (in->dst < 0 || in->src1 < 0 || in->src2 < 0) {
                    return -1;
                }
                break;
            case JOP_OBJECT:
                break;
            case JOP_CALL:
                if (in->imm < 0 || in->imm > 2) {
                    return -1;
                }
                break;
            case JOP_FUNC_REF:
            case JOP_DEOPT:
                break;
            default:
                return -1;
        }
    }
    return 0;
}

static int preamble(Buf *b, Fixups *fx, const JitInstr *in, int idx)
{
    if (in->op == JOP_LABEL) {
        return 0;
    }
    if (in->safepoint || in->op == JOP_SAFEPOINT) {
        EMIT(b, 0x48, 0x83, 0x7B, 0x08, 0x00);
        if (jcc(b, fx, 0x85, 1, idx) != 0) {
            return -1;
        }
    }
    EMIT(b, 0x48, 0x83, 0x3B, 0x00);
    if (jcc(b, fx, 0x8E, 1, idx) != 0) {
        return -1;
    }
    if (in->op != JOP_SAFEPOINT) {
        EMIT(b, 0x48, 0xFF, 0x0B);
    }
    return 0;
}


#define JIT_NONE_WORD 0x8000000000000002ULL

static int emit_int_divmod(Buf *b, Fixups *fx, const JitInstr *in, int idx)
{
    int is_mod = in->op == JOP_MOD_INT;
    size_t j_normal, j_done;

    ld_rax(b, in->src1);
    ld_rcx(b, in->src2);
    if (guard_int(b, fx, 0, idx) != 0 || guard_int(b, fx, 1, idx) != 0) {
        return -1;
    }
    EMIT(b, 0x48, 0xC1, 0xF8, 0x03);
    EMIT(b, 0x48, 0xC1, 0xF9, 0x03);
    EMIT(b, 0x48, 0x85, 0xC9);
    if (jcc(b, fx, 0x84, 2, idx) != 0) {
        return -1;
    }
    EMIT(b, 0x48, 0x83, 0xF9, 0xFF);
    EMIT(b, 0x75);
    j_normal = b->len;
    buf_byte(b, 0);
    if (is_mod) {
        EMIT(b, 0x31, 0xC0);
    } else {
        EMIT(b, 0x48, 0xF7, 0xD8);
        EMIT(b, 0x48, 0xBA);
        buf_u64(b, (uint64_t)JIT_INT_MAX);
        EMIT(b, 0x48, 0x39, 0xD0);
        if (jcc(b, fx, 0x8F, 2, idx) != 0) {
            return -1;
        }
    }
    EMIT(b, 0xEB);
    j_done = b->len;
    buf_byte(b, 0);

    b->data[j_normal] = (uint8_t)(b->len - (j_normal + 1));
    EMIT(b, 0x48, 0x99);
    EMIT(b, 0x48, 0xF7, 0xF9);
    if (is_mod) {
        EMIT(b, 0x48, 0x89, 0xD0);
    }

    b->data[j_done] = (uint8_t)(b->len - (j_done + 1));
    EMIT(b, 0x48, 0xC1, 0xE0, 0x03);
    EMIT(b, 0x48, 0x83, 0xC8, 0x01);
    st_rax(b, in->dst);
    return 0;
}


static int emit_float_op(Buf *b, Fixups *fx, const JitInstr *in, int idx)
{
#ifdef _WIN32
    (void)b; (void)fx; (void)in; (void)idx;
    return -1;
#else
    int64_t op;
    switch (in->op) {
        case JOP_ADD_FLOAT:   op = 0; break;
        case JOP_SUB_FLOAT:   op = 1; break;
        case JOP_MUL_FLOAT:   op = 2; break;
        case JOP_DIV_FLOAT:   op = 3; break;
        default:              op = 4; break;
    }
    if (op == 4) {
        EMIT(b, 0x48, 0xBA);
        buf_u64(b, (uint64_t)in->imm);
        EMIT(b, 0x31, 0xC9);
    } else {
        EMIT(b, 0x48, 0x8B, 0x97);
        buf_u32(b, (uint32_t)in->src1 * 8u);
        EMIT(b, 0x48, 0x8B, 0x8F);
        buf_u32(b, (uint32_t)in->src2 * 8u);
    }
    EMIT(b, 0x48, 0x83, 0x7B, 0x20, 0x00);
    if (jcc(b, fx, 0x84, 2, idx) != 0) {
        return -1;
    }
    EMIT(b, 0x57);
    EMIT(b, 0x56);
    EMIT(b, 0x48, 0x83, 0xEC, 0x10);
    EMIT(b, 0x48, 0x89, 0xDF);
    EMIT(b, 0xBE);
    buf_u32(b, (uint32_t)op);
    EMIT(b, 0x4C, 0x8D, 0x04, 0x24);
    EMIT(b, 0x48, 0x8B, 0x43, 0x20);
    EMIT(b, 0xFF, 0xD0);
    EMIT(b, 0x48, 0x8B, 0x0C, 0x24);
    EMIT(b, 0x48, 0x83, 0xC4, 0x10);
    EMIT(b, 0x5E);
    EMIT(b, 0x5F);
    EMIT(b, 0x85, 0xC0);
    if (jcc(b, fx, 0x85, 2, idx) != 0) {
        return -1;
    }
    EMIT(b, 0x48, 0x89, 0x8F);
    buf_u32(b, (uint32_t)in->dst * 8u);
    return 0;
#endif
}


static int emit_object_op_at(Buf *b, Fixups *fx, int idx, uint8_t off)
{
#ifdef _WIN32
    (void)b; (void)fx; (void)idx; (void)off;
    return -1;
#else
    EMIT(b, 0x48, 0x83, 0x7B, off, 0x00);
    if (jcc(b, fx, 0x84, 2, idx) != 0) {
        return -1;
    }
    EMIT(b, 0x57);
    EMIT(b, 0x56);
    EMIT(b, 0x48, 0x89, 0xDF);
    EMIT(b, 0xBE);
    buf_u32(b, (uint32_t)idx);
    EMIT(b, 0x48, 0x8B, 0x43, off);
    EMIT(b, 0xFF, 0xD0);
    EMIT(b, 0x5E);
    EMIT(b, 0x5F);
    EMIT(b, 0x85, 0xC0);
    return jcc(b, fx, 0x85, 2, idx);
#endif
}


static int emit_object_op(Buf *b, Fixups *fx, const JitInstr *in, int idx)
{
    (void)in;
    return emit_object_op_at(b, fx, idx, 0x28);
}

static int emit_direct_call(Buf *b, Fixups *fx, const JitInstr *in, int idx)
{
#ifdef _WIN32
    (void)b; (void)fx; (void)in; (void)idx;
    return -1;
#else
    (void)in;
    EMIT(b, 0x57);
    EMIT(b, 0x56);
    EMIT(b, 0x48, 0x83, 0xEC, 0x10);
    EMIT(b, 0x48, 0x89, 0xDF);
    EMIT(b, 0xBE);
    buf_u32(b, (uint32_t)idx);
    EMIT(b, 0x48, 0x8D, 0x14, 0x24);
    EMIT(b, 0x48, 0x8B, 0x43, 0x30);
    EMIT(b, 0xFF, 0xD0);
    EMIT(b, 0x48, 0x8B, 0x0C, 0x24);
    EMIT(b, 0x48, 0x83, 0xC4, 0x10);
    EMIT(b, 0x5E);
    EMIT(b, 0x5F);
    EMIT(b, 0x48, 0x89, 0xCF);
    EMIT(b, 0x85, 0xC0);
    if (jcc(b, fx, 0x84, 0, idx + 1) != 0) {
        return -1;
    }
    EMIT(b, 0x83, 0xF8, 0x01);
    if (jcc(b, fx, 0x84, 2, idx) != 0) {
        return -1;
    }
    EMIT(b, 0x48, 0xC7, 0x06);
    buf_u32(b, 0xFFFFFFFFu);
    EMIT(b, 0xB8, 0x01, 0x00, 0x00, 0x00);
    EMIT(b, 0x5B);
    EMIT(b, 0xC3);
    return 0;
#endif
}

static int codegen(const JitInstr *code, size_t n, Buf *b)
{
    size_t *ioff = malloc(sizeof *ioff * (n + 1));

    int    cap  = (int)(n * 8 + 8);
    Fixup *list = malloc(sizeof *list * (size_t)cap);
    Fixups fx   = {list, 0, cap};
    if (!ioff || !list) {
        free(ioff);
        free(list);
        return -1;
    }

#ifdef _WIN32
    EMIT(b, 0x57);
    EMIT(b, 0x56);
    EMIT(b, 0x48, 0x89, 0xCF);
    EMIT(b, 0x48, 0x89, 0xD6);
    EMIT(b, 0x4C, 0x89, 0xC2);
#endif
    EMIT(b, 0x53);
    EMIT(b, 0x48, 0x89, 0xD3);
    EMIT(b, 0x48, 0x8B, 0x4B, 0x10);
    EMIT(b, 0x48, 0x8D, 0x15);
    size_t lea_disp = b->len;
    buf_u32(b, 0);
    EMIT(b, 0x48, 0x63, 0x04, 0x8A);
    EMIT(b, 0x48, 0x01, 0xD0);
    EMIT(b, 0xFF, 0xE0);

    for (size_t i = 0; i < n; i++) {
        const JitInstr *in  = &code[i];
        int             idx = (int)i;
        ioff[i]             = b->len;
        if (preamble(b, &fx, in, idx) != 0) {
            goto fail;
        }

        switch (in->op) {
            case JOP_CONST: {
                uint64_t w = ((uint64_t)in->imm << 3) | JIT_TAG_INT;
                EMIT(b, 0x48, 0xB8);
                buf_u64(b, w);
                st_rax(b, in->dst);
                break;
            }
            case JOP_MOVE:
                ld_rax(b, in->src1);
                st_rax(b, in->dst);
                break;

            case JOP_ADD_INT:
            case JOP_SUB_INT:

                ld_rax(b, in->src1);
                ld_rcx(b, in->src2);
                if (guard_int(b, &fx, 0, idx) != 0) {
                    goto fail;
                }
                if (guard_int(b, &fx, 1, idx) != 0) {
                    goto fail;
                }
                EMIT(b, 0x48, 0x83, 0xE9, 0x01);
                if (in->op == JOP_ADD_INT) {
                    EMIT(b, 0x48, 0x01, 0xC8);
                } else {
                    EMIT(b, 0x48, 0x29, 0xC8);
                }
                if (jcc(b, &fx, 0x80, 2, idx) != 0) {
                    goto fail;
                }
                st_rax(b, in->dst);
                break;

            case JOP_MUL_INT:
                ld_rax(b, in->src1);
                ld_rcx(b, in->src2);
                if (guard_int(b, &fx, 0, idx) != 0) {
                    goto fail;
                }
                if (guard_int(b, &fx, 1, idx) != 0) {
                    goto fail;
                }
                EMIT(b, 0x48, 0xC1, 0xF8, 0x03);
                EMIT(b, 0x48, 0xC1, 0xF9, 0x03);
                EMIT(b, 0x48, 0x0F, 0xAF, 0xC1);
                if (jcc(b, &fx, 0x80, 2, idx) != 0) {
                    goto fail;
                }

                EMIT(b, 0x48, 0x89, 0xC2);
                EMIT(b, 0x48, 0xC1, 0xE2, 0x03);
                EMIT(b, 0x48, 0xC1, 0xFA, 0x03);
                EMIT(b, 0x48, 0x39, 0xC2);
                if (jcc(b, &fx, 0x85, 2, idx) != 0) {
                    goto fail;
                }
                EMIT(b, 0x48, 0xC1, 0xE0, 0x03);
                EMIT(b, 0x48, 0x83, 0xC8, 0x01);
                st_rax(b, in->dst);
                break;

            case JOP_ICMP:
                ld_rax(b, in->src1);
                ld_rcx(b, in->src2);
                if (guard_int(b, &fx, 0, idx) != 0) {
                    goto fail;
                }
                if (guard_int(b, &fx, 1, idx) != 0) {
                    goto fail;
                }

                EMIT(b, 0x48, 0x39, 0xC8);
                EMIT(b, 0x0F, (uint8_t)setcc_opcode(in->cmp), 0xC0);
                EMIT(b, 0x0F, 0xB6, 0xC0);
                EMIT(b, 0x48, 0xC1, 0xE0, 0x03);
                EMIT(b, 0x48, 0x83, 0xC0, 0x02);
                st_rax(b, in->dst);
                break;

            case JOP_BR:
                ld_rax(b, in->src1);
                EMIT(b, 0x48, 0x83, 0xF8, JIT_TRUE);
                if (jcc(b, &fx, 0x84, 0, in->target) != 0) {
                    goto fail;
                }
                EMIT(b, 0x48, 0x83, 0xF8, JIT_FALSE);
                if (jcc(b, &fx, 0x85, 2, idx) != 0) {
                    goto fail;
                }
                if (in->has_false) {
                    if (jmp(b, &fx, in->target_f) != 0) {
                        goto fail;
                    }
                }
                break;

            case JOP_JMP:
                if (jmp(b, &fx, in->target) != 0) {
                    goto fail;
                }
                break;

            case JOP_LABEL:
            case JOP_SAFEPOINT:
                break;

            case JOP_RET:
                if (in->src1 >= 0) {
                    ld_rax(b, in->src1);
                } else {
                    EMIT(b, 0xB8, 0x01, 0x00, 0x00, 0x00);
                }
                EMIT(b, 0x48, 0x89, 0x06);
                EMIT(b, 0x31, 0xC0);
                emit_epilogue(b);
                break;

            case JOP_CONST_BOOL:
                EMIT(b, 0x48, 0xB8);
                buf_u64(b, in->imm ? JIT_TRUE : JIT_FALSE);
                st_rax(b, in->dst);
                break;

            case JOP_CONST_NONE:
                EMIT(b, 0x48, 0xB8);
                buf_u64(b, JIT_NONE_WORD);
                st_rax(b, in->dst);
                break;

            case JOP_DIV_INT:
            case JOP_MOD_INT:
                if (emit_int_divmod(b, &fx, in, idx) != 0) {
                    goto fail;
                }
                break;

            case JOP_CONST_FLOAT:
            case JOP_ADD_FLOAT:
            case JOP_SUB_FLOAT:
            case JOP_MUL_FLOAT:
            case JOP_DIV_FLOAT:
                if (emit_float_op(b, &fx, in, idx) != 0) {
                    goto fail;
                }
                break;

            case JOP_OBJECT:
                if (emit_object_op(b, &fx, in, idx) != 0) {
                    goto fail;
                }
                break;

            case JOP_FUNC_REF:
                if (emit_object_op_at(b, &fx, idx, 0x38) != 0) {
                    goto fail;
                }
                break;

            case JOP_DEOPT:
                EMIT(b, 0x31, 0xC0);
                if (jcc(b, &fx, 0x84, 2, idx) != 0) {
                    goto fail;
                }
                break;

            case JOP_CALL:
                if (in->imm == 0 || in->imm == 2) {
                    if (emit_direct_call(b, &fx, in, idx) != 0) {
                        goto fail;
                    }
                    break;
                }
                if (in->imm != 1) {
                    goto fail;
                }
                EMIT(b, 0x31, 0xC0);
                if (jcc(b, &fx, 0x84, 2, idx) != 0) {
                    goto fail;
                }
                break;

            default:
                goto fail;
        }
    }

    ioff[n] = b->len;
    emit_deopt_stub(b, (int)n);

    for (int k = 0; k < fx.count; k++) {
        Fixup *f = &fx.list[k];
        size_t target;
        if (f->is_deopt) {
            target = b->len;
            if (f->is_deopt == 2) {
                EMIT(b, 0x48, 0xFF, 0x03);
            }
            emit_deopt_stub(b, f->index);
        } else {
            target = ioff[f->index];
        }
        int32_t  rel = (int32_t)((int64_t)target - (int64_t)(f->pos + 4));
        uint32_t u   = (uint32_t)rel;
        for (int j = 0; j < 4; j++) {
            b->data[f->pos + j] = (uint8_t)(u >> (8 * j));
        }
    }

    size_t table = b->len;
    for (size_t k = 0; k <= n; k++) {
        int32_t rel = (int32_t)((int64_t)ioff[k] - (int64_t)table);
        buf_u32(b, (uint32_t)rel);
    }
    {
        int32_t  rel = (int32_t)((int64_t)table - (int64_t)(lea_disp + 4));
        uint32_t u   = (uint32_t)rel;
        for (int j = 0; j < 4; j++) {
            b->data[lea_disp + j] = (uint8_t)(u >> (8 * j));
        }
    }

    free(ioff);
    free(list);
    return b->failed ? -1 : 0;

fail:
    free(ioff);
    free(list);
    return -1;
}

#if JIT_SUPPORTED
static int install(JitFunc *f, const uint8_t *code, size_t len)
{
#ifdef _WIN32
    SYSTEM_INFO si;
    GetSystemInfo(&si);
    size_t page = (size_t)si.dwPageSize;
#else
    size_t page = (size_t)sysconf(_SC_PAGESIZE);
#endif
    size_t sz = (len + page - 1) / page * page;
#ifdef _WIN32
    uint8_t *m = (uint8_t *)VirtualAlloc(NULL, sz, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (!m) return -1;
    memcpy(m, code, len);
    DWORD oldProtect;
    if (!VirtualProtect(m, sz, PAGE_EXECUTE_READ, &oldProtect)) {
        VirtualFree(m, 0, MEM_RELEASE);
        return -1;
    }
    FlushInstructionCache(GetCurrentProcess(), m, sz);
#else
    uint8_t *m = mmap(NULL, sz, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (m == MAP_FAILED) return -1;
    memcpy(m, code, len);
    if (mprotect(m, sz, PROT_READ | PROT_EXEC) != 0) {
        munmap(m, sz);
        return -1;
    }
#endif
    f->mem = m;
    f->mem_size = sz;
    f->entry = (JitEntry)(void *)m;
    return 0;
}
#endif

int jit_compile(JitFunc *f)
{
#if JIT_SUPPORTED
    if (f->mem) {
        return 0;
    }
    if (validate(f->code, f->count) != 0) {
        return -1;
    }
    Buf b  = {0};
    int rc = codegen(f->code, f->count, &b);
    if (rc == 0) {
        rc = install(f, b.data, b.len);
    }
    free(b.data);
    if (rc == 0 && f->store) {
        JitStoreCodeNormal *wc = malloc(sizeof *wc);
        if (wc) {
            wc->code = f->mem;
            wc->size = f->mem_size;
            jitstore_add_version(f->store, wc, 1, 0, 0, 0, 0, f->mem_size, 0, 0);
        }
    }
    return rc;
#else
    (void)f;
    return -1;
#endif
}

int jit_run(JitFunc *f, uint64_t *regs, uint64_t *out, JitCtx *ctx)
{
    if (ctx->start < 0 || (size_t)ctx->start > f->count) {
        out[0] = (uint64_t)ctx->start;
        return JIT_DEOPT;
    }
    int64_t ctx_arr[3] = {ctx->reductions, ctx->gc_pending, ctx->start};
    return jitstore_run(f->store, 0, regs, out, ctx_arr);
}

void jit_init(JitFunc *f, const JitInstr *code, size_t count)
{
    memset(f, 0, sizeof *f);
    f->code  = code;
    f->count = count;
    f->state = JIT_COLD;
    f->store = jitstore_slot_new_fn(NULL, normal_store_run, normal_store_release);
}

int jit_execute(JitFunc *f, uint64_t *regs, uint64_t *out)
{
    if (jitstore_state(f->store) == JITSTORE_REJECTED) {
        return JIT_NOT_RUN;
    }
    if (jitstore_state(f->store) == JITSTORE_COLD) {
        if (f->calls < JIT_THRESHOLD) {
            f->calls++;
        }
        if (f->calls < JIT_THRESHOLD) {
            return JIT_NOT_RUN;
        }
        if (jit_compile(f) != 0) {
            jitstore_reject(f->store);
            return JIT_NOT_RUN;
        }
    }

    JitCtx ctx = {(int64_t)1 << 61, 0, 0};
    return jit_run(f, regs, out, &ctx);
}

void jit_free(JitFunc *f)
{
    if (f->store) {
        jitstore_slot_free(f->store);
        f->store = NULL;
    }
    f->mem   = NULL;
    f->entry = NULL;
    f->state = JIT_COLD;
}


typedef struct {
    JitFunc   f;
    JitInstr *code;
    size_t    refcount;
    int       cached;
} NkJit;

typedef struct {
    NkJit             *h;
    int64_t           *words;
    size_t             count;
    unsigned long long last_used;
} NkEntry;

static NkEntry            nk_cache[NKJIT_CACHE_CAPACITY];
static size_t             nk_n     = 0;
static unsigned long long nk_clock = 0;
static JitCacheLock nk_lock = JITCACHE_LOCK_INIT;
static size_t             nk_hits = 0, nk_misses = 0, nk_evictions = 0;

static void decode_words(JitInstr *code, const int64_t *words, size_t count)
{
    for (size_t i = 0; i < count; i++) {
        const int64_t *w  = words + i * NKJIT_WORDS;
        code[i].op        = (JitOp)w[0];
        code[i].dst       = (int)w[1];
        code[i].src1      = (int)w[2];
        code[i].src2      = (int)w[3];
        code[i].imm       = w[4];
        code[i].cmp       = (JitCmp)w[5];
        code[i].target    = (int)w[6];
        code[i].has_false = (int)w[7];
        code[i].target_f  = (int)w[8];
        code[i].safepoint = (int)w[9];
    }
}

static void nk_unref(NkJit *h)
{
    if (h->refcount > 0) {
        h->refcount--;
    }
    if (h->refcount == 0) {
        jit_free(&h->f);
        free(h->code);
        free(h);
    }
}

static void nk_remove(size_t i)
{
    NkJit *h = nk_cache[i].h;
    free(nk_cache[i].words);
    nk_cache[i] = nk_cache[--nk_n];
    h->cached   = 0;
    nk_unref(h);
}

static size_t nk_find(const int64_t *words, size_t count)
{
    for (size_t i = 0; i < nk_n; i++) {
        if (nk_cache[i].count == count &&
            memcmp(nk_cache[i].words, words, count * NKJIT_WORDS * sizeof *words) == 0) {
            return i;
        }
    }
    return (size_t)-1;
}

static void *nkjit_cache_lookup_locked(const int64_t *words, size_t count)
{
    size_t i = nk_find(words, count);
    if (i == (size_t)-1) {
        nk_misses++;
        return NULL;
    }
    nk_hits++;
    nk_cache[i].last_used = ++nk_clock;
    nk_cache[i].h->refcount++;
    return nk_cache[i].h;
}

void *nkjit_cache_lookup(const int64_t *words, size_t count)
{
    jitcache_lock(&nk_lock);
    void * r = nkjit_cache_lookup_locked(words, count);
    jitcache_unlock(&nk_lock);
    return r;
}

static void nkjit_cache_invalidate_locked(const int64_t *words, size_t count)
{
    size_t i = nk_find(words, count);
    if (i != (size_t)-1) {
        nk_remove(i);
    }
}

void nkjit_cache_invalidate(const int64_t *words, size_t count)
{
    jitcache_lock(&nk_lock);
    nkjit_cache_invalidate_locked(words, count);
    jitcache_unlock(&nk_lock);
}

static void nkjit_cache_stats_locked(size_t *hits, size_t *misses, size_t *evictions, size_t *size)
{
    if (hits) {
        *hits = nk_hits;
    }
    if (misses) {
        *misses = nk_misses;
    }
    if (evictions) {
        *evictions = nk_evictions;
    }
    if (size) {
        *size = nk_n;
    }
}

void nkjit_cache_stats(size_t *hits, size_t *misses, size_t *evictions, size_t *size)
{
    jitcache_lock(&nk_lock);
    nkjit_cache_stats_locked(hits, misses, evictions, size);
    jitcache_unlock(&nk_lock);
}

static int nk_make_room(void)
{
    if (nk_n < NKJIT_CACHE_CAPACITY) {
        return 0;
    }
    size_t victim = (size_t)-1;
    for (size_t i = 0; i < nk_n; i++) {
        if (nk_cache[i].h->refcount == 1 &&
            (victim == (size_t)-1 || nk_cache[i].last_used < nk_cache[victim].last_used)) {
            victim = i;
        }
    }
    if (victim == (size_t)-1) {
        return -1;
    }
    nk_evictions++;
    nk_remove(victim);
    return 0;
}

static NkJit *nk_build(const int64_t *words, size_t count)
{
    JitInstr *code = calloc(count, sizeof *code);
    NkJit    *h    = calloc(1, sizeof *h);
    if (!code || !h) {
        free(code);
        free(h);
        return NULL;
    }
    decode_words(code, words, count);
    jit_init(&h->f, code, count);
    if (jit_compile(&h->f) != 0) {
        free(code);
        free(h);
        return NULL;
    }
    h->code     = code;
    h->refcount = 1;
    return h;
}

static void *nkjit_compile_locked(const int64_t *words, size_t count)
{
    if (count == 0) {
        return NULL;
    }
    void *hit = nkjit_cache_lookup_locked(words, count);
    if (hit) {
        return hit;
    }
    NkJit *h = nk_build(words, count);
    if (!h) {
        return NULL;
    }
    if (nk_make_room() == 0) {
        int64_t *copy = malloc(count * NKJIT_WORDS * sizeof *copy);
        if (copy) {
            memcpy(copy, words, count * NKJIT_WORDS * sizeof *copy);
            nk_cache[nk_n].h         = h;
            nk_cache[nk_n].words     = copy;
            nk_cache[nk_n].count     = count;
            nk_cache[nk_n].last_used = ++nk_clock;
            nk_n++;
            h->cached = 1;
            h->refcount++;
        }
    }
    return h;
}

void *nkjit_compile(const int64_t *words, size_t count)
{
    jitcache_lock(&nk_lock);
    void * r = nkjit_compile_locked(words, count);
    jitcache_unlock(&nk_lock);
    return r;
}

static int nkjit_run_locked(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    NkJit *h = handle;
    if (!h) {
        return JIT_NOT_RUN;
    }
    JitCtx c  = {ctx[0], ctx[1], ctx[2]};
    int    rc = jit_run(&h->f, regs, out, &c);
    ctx[0]    = c.reductions;
    return rc;
}

int nkjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    jitcache_lock(&nk_lock);
    int r = nkjit_run_locked(handle, regs, out, ctx);
    jitcache_unlock(&nk_lock);
    return r;
}

static void nkjit_release_locked(void *handle)
{
    if (handle) {
        nk_unref((NkJit *)handle);
    }
}

void nkjit_release(void *handle)
{
    jitcache_lock(&nk_lock);
    nkjit_release_locked(handle);
    jitcache_unlock(&nk_lock);
}

#endif /* defined(__x86_64__) */
