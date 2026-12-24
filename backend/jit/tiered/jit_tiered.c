#include <stddef.h>
#include "jit_tiered.h"
#include "jit_store.h"

#include <stdlib.h>
#include <string.h>
#if !defined(_WIN32)
#include <sys/mman.h>
#endif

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
    EMIT(b, 0x4C, 0x89, 0x33);
    EMIT(b, 0x48, 0x83, 0xC4, 0x08);
    EMIT(b, 0x41, 0x5E);
    EMIT(b, 0x41, 0x5D);
    EMIT(b, 0x41, 0x5C);
    EMIT(b, 0x5B);
#ifdef _WIN32
    EMIT(b, 0x5E);
    EMIT(b, 0x5F);
#endif
    EMIT(b, 0xC3);
}

static void emit_deopt_stub(Buf *b, int index)
{
    EMIT(b, 0x49, 0xC7, 0x45, 0x00);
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
            case JOP_CONST_FLOAT:
                if (in->dst < 0) {
                    return -1;
                }
                break;
            case JOP_DIV_INT:
            case JOP_MOD_INT:
            case JOP_ADD_FLOAT:
            case JOP_SUB_FLOAT:
            case JOP_MUL_FLOAT:
            case JOP_DIV_FLOAT:
                if (in->dst < 0 || in->src1 < 0 || in->src2 < 0) {
                    return -1;
                }
                break;
            case JOP_CALL:
                if (in->imm < 0 || in->imm > 2) {
                    return -1;
                }
                if (in->imm == 2 && (in->src1 < 0 || in->src2 < 0 || in->cmp < 0)) {
                    return -1;
                }
                break;
            case JOP_FUNC_REF:
                if (in->dst < 0) {
                    return -1;
                }
                break;
            case JOP_OBJECT:
                break;
            case JOP_DEOPT:
                break;
            case JOP_SELF:
                if (in->dst < 0) {
                    return -1;
                }
                break;
            case JOP_LEN:
            case JOP_TO_STRING:
                if (in->dst < 0 || in->src2 < 1 || in->cmp < 1) {
                    return -1;
                }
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
    EMIT(b, 0x49, 0x83, 0xFE, 0x00);
    if (jcc(b, fx, 0x8E, 1, idx) != 0) {
        return -1;
    }
    if (in->op != JOP_SAFEPOINT) {
        EMIT(b, 0x49, 0xFF, 0xCE);
    }
    return 0;
}


static uint64_t reg_bit(int r)
{
    return (r >= 0 && r < 64) ? (1ULL << r) : 0;
}

static int has_int_guards(const JitInstr *in)
{
    return in->op == JOP_ADD_INT || in->op == JOP_SUB_INT || in->op == JOP_MUL_INT ||
           in->op == JOP_ICMP;
}

static uint64_t facts_after(const JitInstr *in)
{
    switch (in->op) {
        case JOP_CONST:
            return reg_bit(in->dst);
        case JOP_ADD_INT:
        case JOP_SUB_INT:
        case JOP_MUL_INT:
            return reg_bit(in->src1) | reg_bit(in->src2) | reg_bit(in->dst);
        case JOP_ICMP:
            return (reg_bit(in->src1) | reg_bit(in->src2)) & ~reg_bit(in->dst);
        default:
            return 0;
    }
}

static int check_int_in_place(Buf *b, Fixups *fx, int reg, int idx)
{
    EMIT(b, 0x8A, 0x87);
    buf_u32(b, (uint32_t)reg * 8u);
    EMIT(b, 0x24, 0x07);
    EMIT(b, 0x3C, 0x01);
    return jcc(b, fx, 0x85, 1, idx);
}

static void cmp_in_place(Buf *b, int reg, uint8_t imm)
{
    EMIT(b, 0x48, 0x83, 0xBF);
    buf_u32(b, (uint32_t)reg * 8u);
    EMIT(b, imm);
}

static int jmp_pre(Buf *b, Fixups *fx, int index)
{
    EMIT(b, 0xE9);
    if (fix_add(fx, b->len, 3, index) != 0) {
        return -1;
    }
    buf_u32(b, 0);
    return 0;
}


static int (*rt_make_float)(void *env, uint64_t bits, uint64_t *out)            = NULL;
static int (*rt_unbox_float)(void *env, uint64_t word, uint64_t *bits)          = NULL;
static int (*rt_enter)(void *env, int64_t idx, int64_t *ctx, void **res)        = NULL;
static uint64_t *(*rt_leave)(void *env, int64_t *ctx, uint64_t value)           = NULL;
static void (*rt_resume)(void *env, int64_t pc)                                 = NULL;
static int (*rt_funcref)(void *env, int64_t idx)                                = NULL;
static int (*rt_object)(void *env, int64_t idx, int64_t *ctx)                   = NULL;
static int (*rt_promote)(void *env, void *owner) = NULL;
static int (*rt_builtin)(void *env, int64_t op, uint64_t a, uint64_t *out) = NULL;
static int (*rt_float_step)(void *env, int64_t op, uint64_t a, uint64_t b, uint64_t *out) = NULL;

int jit_rt_step(JitCtx *ctx, uint64_t *regs, int64_t idx)
{
    const JitInstr *in  = &ctx->code[idx];
    uint64_t        out = 0;

    switch (in->op) {
        case JOP_DIV_INT:
        case JOP_MOD_INT: {
            uint64_t a = regs[in->src1];
            uint64_t b = regs[in->src2];
            int64_t  x, y, r;
            if ((a & 7u) != JIT_TAG_INT || (b & 7u) != JIT_TAG_INT) {
                return 1;
            }
            x = (int64_t)a >> 3;
            y = (int64_t)b >> 3;
            if (y == 0) {
                return 1;
            }
            if (in->op == JOP_DIV_INT) {
                r = x / y;
                if (r > JIT_INT_MAX) {
                    return 1;
                }
            } else {
                r = (y == -1) ? 0 : x % y;
            }
            regs[in->dst] = ((uint64_t)r << 3) | JIT_TAG_INT;
            return 0;
        }

        case JOP_CONST_FLOAT:
            if (!rt_make_float || rt_make_float(ctx->env, (uint64_t)in->imm, &out) != 0) {
                return 1;
            }
            regs[in->dst] = out;
            return 0;

        case JOP_LEN:
        case JOP_TO_STRING: {
            const JitView *v   = (const JitView *)ctx->env;
            uint64_t       out = 0;
            int64_t        reg = v->args[in->src2 - 1];
            if (!rt_builtin || reg < 0) {
                return 1;
            }
            if (rt_builtin(ctx->env, in->op == JOP_LEN ? 0 : 1, regs[reg], &out) != 0) {
                return 1;
            }
            if (in->has_false) {
                regs[in->dst] = out;
            }
            return 0;
        }

        case JOP_ADD_FLOAT:
        case JOP_SUB_FLOAT:
        case JOP_MUL_FLOAT:
        case JOP_DIV_FLOAT: {
            uint64_t abits = 0, bbits = 0, rbits = 0;
            double   x, y, r;
            if (rt_float_step) {
                int64_t op = in->op == JOP_ADD_FLOAT ? 0 : in->op == JOP_SUB_FLOAT ? 1
                           : in->op == JOP_MUL_FLOAT ? 2 : 3;
                if (rt_float_step(ctx->env, op, regs[in->src1], regs[in->src2], &out) != 0) {
                    return 1;
                }
                regs[in->dst] = out;
                return 0;
            }
            if (!rt_make_float || !rt_unbox_float) {
                return 1;
            }
            if (rt_unbox_float(ctx->env, regs[in->src1], &abits) != 0 ||
                rt_unbox_float(ctx->env, regs[in->src2], &bbits) != 0) {
                return 1;
            }
            memcpy(&x, &abits, sizeof x);
            memcpy(&y, &bbits, sizeof y);
            if (in->op == JOP_DIV_FLOAT && y == 0.0) {
                return 1;
            }
            switch (in->op) {
                case JOP_ADD_FLOAT:
                    r = x + y;
                    break;
                case JOP_SUB_FLOAT:
                    r = x - y;
                    break;
                case JOP_MUL_FLOAT:
                    r = x * y;
                    break;
                default:
                    r = x / y;
                    break;
            }
            memcpy(&rbits, &r, sizeof rbits);
            if (rt_make_float(ctx->env, rbits, &out) != 0) {
                return 1;
            }
            regs[in->dst] = out;
            return 0;
        }

        case JOP_FUNC_REF:
            return rt_funcref ? rt_funcref(ctx->env, idx) : 1;

        case JOP_OBJECT:
            return rt_object ? rt_object(ctx->env, idx, (int64_t *)ctx) : 1;

        default:
            return 1;
    }
}

void jitrt_install(int (*make_float)(void *env, uint64_t bits, uint64_t *out),
                   int (*unbox_float)(void *env, uint64_t word, uint64_t *bits))
{
    rt_make_float  = make_float;
    rt_unbox_float = unbox_float;
}

void jitrt_install_builtin(int (*step)(void *env, int64_t op, uint64_t a, uint64_t *out))
{
    rt_builtin = step;
}

void jitrt_install_promote(int (*promote)(void *env, void *owner))
{
    rt_promote = promote;
}

void jitrt_install_float(int (*step)(void *env, int64_t op, uint64_t a, uint64_t b, uint64_t *out))
{
    rt_float_step = step;
}

void jitrt_install_calls(int (*enter)(void *env, int64_t idx, int64_t *ctx, void **res),
                         uint64_t *(*leave)(void *env, int64_t *ctx, uint64_t value),
                         void (*resume)(void *env, int64_t pc),
                         int (*funcref)(void *env, int64_t idx))
{
    rt_enter   = enter;
    rt_leave   = leave;
    rt_resume  = resume;
    rt_funcref = funcref;
}

void jitrt_install_objects(int (*step)(void *env, int64_t idx, int64_t *ctx))
{
    rt_object = step;
}

#define VM_AT(arr, i) ((arr)[(i) - 1])

static int fast_enter(JitCtx *ctx, int64_t idx, const JitInstr *in, void **res)
{
    const JitView     *v      = (const JitView *)ctx->env;
    JitFrame          *frames = v->frames;
    uint64_t          *stack  = v->stack;
    int64_t            depth  = *v->depth;
    int64_t            callee = in->src1;
    int64_t            argc   = in->cmp;
    const JitFuncInfo *fi;
    int64_t            extent, base, caller_base, a;

    if (depth < 1 || depth >= v->frames_len || callee < 1 || callee >= v->calls_len) {
        return 0;
    }
    fi = &v->calls[callee];
    if (!fi->native || jitstore_state((const JitStoreSlot *)fi->native) != JITSTORE_COMPILED) {
        return 0;
    }
    extent = fi->frame_size;
    if (extent < argc) {
        extent = argc;
    }
    if (extent < 1) {
        extent = 1;
    }
    base = *v->sp;
    if (base < 1 || base + extent - 1 > v->stack_len) {
        return 0;
    }

    caller_base = frames[depth - 1].base;
    frames[depth - 1].pc = (int32_t)(idx + 2);
    for (int64_t i = base; i < base + extent; i++) {
        VM_AT(stack, i) = v->zero;
    }
    for (a = 1; a <= argc; a++) {
        int64_t reg = VM_AT(v->args, in->src2 + a - 1);
        VM_AT(stack, base + a - 1) = VM_AT(stack, caller_base + reg);
    }

    VM_AT(frames, depth + 1).func       = (int32_t)callee;
    VM_AT(frames, depth + 1).reg_count  = (int32_t)extent;
    VM_AT(frames, depth + 1).pc         = 1;
    VM_AT(frames, depth + 1).base       = (int32_t)base;
    VM_AT(frames, depth + 1).ret_dest   = in->dst;
    VM_AT(frames, depth + 1).has_ret    = in->has_false ? 1 : 0;
    VM_AT(frames, depth + 1).owned_mask = fi->owned_mask;
    *v->depth = (int32_t)(depth + 1);
    *v->sp    = (int32_t)(base + extent);

    res[0] = fi->native;
    res[1] = &VM_AT(stack, base);
    return 1;
}

static uint64_t *fast_leave(JitCtx *ctx, uint64_t value)
{
    const JitView *v      = (const JitView *)ctx->env;
    JitFrame      *frames = v->frames;
    uint64_t      *stack  = v->stack;
    int64_t        depth  = *v->depth;
    JitFrame      *fr     = &frames[depth - 1];
    JitFrame      *caller = &frames[depth - 2];
    int64_t        cb;

    *v->sp    = fr->base;
    *v->depth = (int32_t)(depth - 1);
    if (fr->has_ret) {
        VM_AT(stack, caller->base + fr->ret_dest) = value;
    }
    cb = caller->base;
    if (cb >= 1 && cb <= v->stack_len) {
        return &VM_AT(stack, cb);
    }
    return &VM_AT(stack, 1);
}

static uint64_t *jit_call(JitCtx *ctx, int64_t idx, uint64_t *out)
{
    void    *res[2] = {NULL, NULL};
    uint64_t cout   = 0;
    int      rc, fast = 0;

    if (!rt_enter || !jitstore_native_room()) {
        out[0] = (uint64_t)idx;
        ctx->reductions++;
        return NULL;
    }
    if (ctx->code[idx].imm == 2 && fast_enter(ctx, idx, &ctx->code[idx], res)) {
        fast = 1;
    } else if (rt_enter(ctx->env, idx, (int64_t *)ctx, res) != 0) {
        out[0] = (uint64_t)idx;
        ctx->reductions++;
        return NULL;
    }
    if (jitstore_count_call((JitStoreSlot *)res[0], 0) && rt_promote) {
        rt_promote(ctx->env, jitstore_owner((JitStoreSlot *)res[0]));
    }
    ctx->start = 0;
    rc = jitstore_run_nested((JitStoreSlot *)res[0], (uint64_t *)res[1], &cout, (int64_t *)ctx);
    if (rc == JIT_RETURNED) {
        return fast ? fast_leave(ctx, cout) : rt_leave(ctx->env, (int64_t *)ctx, cout);
    }
    if (cout != UINT64_MAX) {
        rt_resume(ctx->env, (int64_t)cout);
    }
    out[0] = UINT64_MAX;
    return NULL;
}

static int emit_call(Buf *b, Fixups *fx, int idx)
{
#ifdef _WIN32
    EMIT(b, 0x48, 0x89, 0xD9);
    EMIT(b, 0xBA);
    buf_u32(b, (uint32_t)idx);
    EMIT(b, 0x4D, 0x89, 0xE8);
    EMIT(b, 0x48, 0x83, 0xEC, 0x20);
#else
    EMIT(b, 0x48, 0x89, 0xDF);
    EMIT(b, 0xBE);
    buf_u32(b, (uint32_t)idx);
    EMIT(b, 0x4C, 0x89, 0xEA);
#endif
    EMIT(b, 0x4C, 0x89, 0x33);
    EMIT(b, 0x48, 0xB8);
    buf_u64(b, (uint64_t)(uintptr_t)&jit_call);
    EMIT(b, 0xFF, 0xD0);
    EMIT(b, 0x4C, 0x8B, 0x33);
#ifdef _WIN32
    EMIT(b, 0x48, 0x83, 0xC4, 0x20);
#endif
    EMIT(b, 0x48, 0x85, 0xC0);
    if (jcc(b, fx, 0x84, 4, idx) != 0) {
        return -1;
    }
    EMIT(b, 0x49, 0x89, 0xC4);
    EMIT(b, 0x48, 0x89, 0xC7);
    return 0;
}

static int jmp_deopt(Buf *b, Fixups *fx, int idx)
{
    EMIT(b, 0xE9);
    if (fix_add(fx, b->len, 2, idx) != 0) {
        return -1;
    }
    buf_u32(b, 0);
    return 0;
}

static int emit_rt_step(Buf *b, Fixups *fx, int idx)
{
#ifdef _WIN32
    EMIT(b, 0x48, 0x89, 0xD9);
    EMIT(b, 0x4C, 0x89, 0xE2);
    EMIT(b, 0x41, 0xB8);
    buf_u32(b, (uint32_t)idx);
    EMIT(b, 0x48, 0x83, 0xEC, 0x20);
#else
    EMIT(b, 0x48, 0x89, 0xDF);
    EMIT(b, 0x4C, 0x89, 0xE6);
    EMIT(b, 0xBA);
    buf_u32(b, (uint32_t)idx);
#endif
    EMIT(b, 0x4C, 0x89, 0x33);
    EMIT(b, 0x48, 0xB8);
    buf_u64(b, (uint64_t)(uintptr_t)&jit_rt_step);
    EMIT(b, 0xFF, 0xD0);
    EMIT(b, 0x4C, 0x8B, 0x33);
#ifdef _WIN32
    EMIT(b, 0x48, 0x83, 0xC4, 0x20);
#endif
    EMIT(b, 0x4C, 0x89, 0xE7);
    EMIT(b, 0x85, 0xC0);
    return jcc(b, fx, 0x85, 2, idx);
}

_Static_assert(offsetof(JitCtx, self_word) == 40, "JOP_SELF encodes ctx->self_word at offset 40");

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

static int codegen(const JitInstr *code, size_t n, Buf *b, int tier)
{
    size_t *entry = malloc(sizeof *entry * (n + 1));
    size_t *pre   = malloc(sizeof *pre * (n + 1));
    int     cap   = (int)(n * 16 + 16);
    Fixup  *list  = malloc(sizeof *list * (size_t)cap);
    Fixups  fx    = {list, 0, cap};
    if (!entry || !pre || !list) {
        free(entry);
        free(pre);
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
    EMIT(b, 0x41, 0x54);
    EMIT(b, 0x41, 0x55);
    EMIT(b, 0x41, 0x56);
    EMIT(b, 0x48, 0x83, 0xEC, 0x08);
    EMIT(b, 0x49, 0x89, 0xFC);
    EMIT(b, 0x49, 0x89, 0xF5);
    EMIT(b, 0x48, 0x89, 0xD3);
    EMIT(b, 0x4C, 0x8B, 0x33);
    EMIT(b, 0x48, 0x8B, 0x4B, 0x10);
    EMIT(b, 0x48, 0x8D, 0x15);
    size_t lea_disp = b->len;
    buf_u32(b, 0);
    EMIT(b, 0x48, 0x63, 0x04, 0x8A);
    EMIT(b, 0x48, 0x01, 0xD0);
    EMIT(b, 0xFF, 0xE0);

    uint64_t facts = 0;

    for (size_t i = 0; i < n; i++) {
        const JitInstr *in    = &code[i];
        int             idx   = (int)i;
        int             guard = has_int_guards(in);

        if (tier == 2 && guard) {
            if (!(facts & reg_bit(in->src1)) && check_int_in_place(b, &fx, in->src1, idx) != 0) {
                goto fail;
            }
            if (in->src2 != in->src1 && !(facts & reg_bit(in->src2)) &&
                check_int_in_place(b, &fx, in->src2, idx) != 0) {
                goto fail;
            }
        }

        pre[i]   = b->len;
        entry[i] = (tier == 2 && guard) ? 0 : pre[i];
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
            case JOP_MUL_INT:
            case JOP_ICMP:
                ld_rax(b, in->src1);
                ld_rcx(b, in->src2);
                if (tier == 1 && (guard_int(b, &fx, 0, idx) != 0 || guard_int(b, &fx, 1, idx) != 0)) {
                    goto fail;
                }

                if (in->op == JOP_ICMP) {
                    EMIT(b, 0x48, 0x39, 0xC8);
                    EMIT(b, 0x0F, (uint8_t)setcc_opcode(in->cmp), 0xC0);
                    EMIT(b, 0x0F, 0xB6, 0xC0);
                    EMIT(b, 0x48, 0xC1, 0xE0, 0x03);
                    EMIT(b, 0x48, 0x83, 0xC0, 0x02);
                    st_rax(b, in->dst);
                    break;
                }
                if (in->op == JOP_MUL_INT) {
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

            case JOP_BR:
                if (tier == 2) {
                    cmp_in_place(b, in->src1, JIT_TRUE);
                } else {
                    ld_rax(b, in->src1);
                    EMIT(b, 0x48, 0x83, 0xF8, JIT_TRUE);
                }
                if (jcc(b, &fx, 0x84, 0, in->target) != 0) {
                    goto fail;
                }
                if (tier == 2) {
                    cmp_in_place(b, in->src1, JIT_FALSE);
                } else {
                    EMIT(b, 0x48, 0x83, 0xF8, JIT_FALSE);
                }
                if (jcc(b, &fx, 0x85, 2, idx) != 0) {
                    goto fail;
                }
                if (in->has_false && jmp(b, &fx, in->target_f) != 0) {
                    goto fail;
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

            case JOP_LEN:
            case JOP_TO_STRING:
            case JOP_CONST_FLOAT:
            case JOP_ADD_FLOAT:
            case JOP_SUB_FLOAT:
            case JOP_MUL_FLOAT:
            case JOP_DIV_FLOAT:
            case JOP_FUNC_REF:
            case JOP_OBJECT:
                if (emit_rt_step(b, &fx, idx) != 0) {
                    goto fail;
                }
                break;

            case JOP_SELF:
                EMIT(b, 0x48, 0x8B, 0x43, 0x28);
                st_rax(b, in->dst);
                break;

            case JOP_DEOPT:
                if (jmp_deopt(b, &fx, idx) != 0) {
                    goto fail;
                }
                break;

            case JOP_CALL:
                if (in->imm == 1) {
                    if (jmp_deopt(b, &fx, idx) != 0) {
                        goto fail;
                    }
                } else if (emit_call(b, &fx, idx) != 0) {
                    goto fail;
                }
                break;

            case JOP_RET:
                if (in->src1 >= 0) {
                    ld_rax(b, in->src1);
                } else {
                    EMIT(b, 0xB8, 0x01, 0x00, 0x00, 0x00);
                }
                EMIT(b, 0x49, 0x89, 0x45, 0x00);
                EMIT(b, 0x31, 0xC0);
                emit_epilogue(b);
                break;

            default:
                goto fail;
        }

        facts = facts_after(in);
    }

    entry[n] = b->len;
    emit_deopt_stub(b, (int)n);

    size_t ret1 = b->len;
    EMIT(b, 0xB8, 0x01, 0x00, 0x00, 0x00);
    emit_epilogue(b);

    if (tier == 2) {
        for (size_t i = 0; i < n; i++) {
            const JitInstr *in = &code[i];
            if (!has_int_guards(in)) {
                continue;
            }
            entry[i] = b->len;
            if (check_int_in_place(b, &fx, in->src1, (int)i) != 0) {
                goto fail;
            }
            if (in->src2 != in->src1 && check_int_in_place(b, &fx, in->src2, (int)i) != 0) {
                goto fail;
            }
            if (jmp_pre(b, &fx, (int)i) != 0) {
                goto fail;
            }
        }
    }

    for (int k = 0; k < fx.count; k++) {
        Fixup *f = &fx.list[k];
        size_t target;
        switch (f->is_deopt) {
            case 0:
                target = entry[f->index];
                break;
            case 3:
                target = pre[f->index];
                break;
            case 4:
                target = ret1;
                break;
            default:
                target = b->len;
                if (f->is_deopt == 2) {
                    EMIT(b, 0x49, 0xFF, 0xC6);
                }
                emit_deopt_stub(b, f->index);
                break;
        }
        int32_t  rel = (int32_t)((int64_t)target - (int64_t)(f->pos + 4));
        uint32_t u   = (uint32_t)rel;
        for (int j = 0; j < 4; j++) {
            b->data[f->pos + j] = (uint8_t)(u >> (8 * j));
        }
    }

    size_t table = b->len;
    for (size_t k = 0; k <= n; k++) {
        int32_t rel = (int32_t)((int64_t)entry[k] - (int64_t)table);
        buf_u32(b, (uint32_t)rel);
    }
    {
        int32_t  rel = (int32_t)((int64_t)table - (int64_t)(lea_disp + 4));
        uint32_t u   = (uint32_t)rel;
        for (int j = 0; j < 4; j++) {
            b->data[lea_disp + j] = (uint8_t)(u >> (8 * j));
        }
    }

    free(entry);
    free(pre);
    free(list);
    return b->failed ? -1 : 0;

fail:
    free(entry);
    free(pre);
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
    int rc = codegen(f->code, f->count, &b, 1);
    if (rc == 0) {
        rc = install(f, b.data, b.len);
    }
    free(b.data);
    return rc;
#else
    (void)f;
    return -1;
#endif
}

int jit_run(JitFunc *f, uint64_t *regs, uint64_t *out, JitCtx *ctx)
{
    ctx->code = f->code;
    if (ctx->start < 0 || (size_t)ctx->start > f->count) {
        out[0] = (uint64_t)ctx->start;
        return JIT_DEOPT;
    }
    return f->entry(regs, out, ctx);
}

void jit_init(JitFunc *f, const JitInstr *code, size_t count)
{
    memset(f, 0, sizeof *f);
    f->code  = code;
    f->count = count;
    f->state = JIT_COLD;
}

int jit_execute(JitFunc *f, uint64_t *regs, uint64_t *out)
{
    if (f->state == JIT_REJECTED) {
        return JIT_NOT_RUN;
    }
    if (f->state == JIT_COLD) {
        if (f->calls < JIT_THRESHOLD) {
            f->calls++;
        }
        if (f->calls < JIT_THRESHOLD) {
            return JIT_NOT_RUN;
        }
        if (jit_compile(f) != 0) {
            f->state = JIT_REJECTED;
            return JIT_NOT_RUN;
        }
        f->state = JIT_COMPILED;
    }

    JitCtx ctx = {(int64_t)1 << 61, 0, 0, NULL, NULL, 0};
    return jit_run(f, regs, out, &ctx);
}

void jit_free(JitFunc *f)
{
#if JIT_SUPPORTED
#ifdef _WIN32
    if (f->mem) VirtualFree(f->mem, 0, MEM_RELEASE);
#else
    if (f->mem) munmap(f->mem, f->mem_size);
#endif
#endif
    f->mem   = NULL;
    f->entry = NULL;
    f->state = JIT_COLD;
}

static int tiered_emit(JitFunc *f, int tier, size_t *bytes)
{
#if JIT_SUPPORTED
    if (validate(f->code, f->count) != 0) {
        return -1;
    }
    Buf b  = {0};
    int rc = codegen(f->code, f->count, &b, tier);
    if (rc == 0) {
        rc = install(f, b.data, b.len);
    }
    if (rc == 0) {
        *bytes = b.len;
    }
    free(b.data);
    return rc;
#else
    (void)f;
    (void)tier;
    (void)bytes;
    return -1;
#endif
}


enum { TIER_BASELINE = 1, TIER_OPTIMIZED = 2 };

typedef struct {
    JitFunc   f;
    JitInstr *code;
    int64_t  *words;
    size_t    count;
    int       tier;
    int       tier2_failed;
    unsigned  calls;
    size_t    code_bytes;
    size_t    refcount;
} TieredJit;

static TieredJit **tj_list = NULL;
static size_t      tj_n    = 0;
static size_t      tj_cap  = 0;

static void decode_words(JitInstr *code, const int64_t *words, size_t count)
{
    for (size_t i = 0; i < count; i++) {
        const int64_t *w  = words + i * TIEREDJIT_WORDS;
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

static size_t tj_find(const int64_t *words, size_t count)
{
    for (size_t i = 0; i < tj_n; i++) {
        if (tj_list[i]->count == count &&
            memcmp(tj_list[i]->words, words, count * TIEREDJIT_WORDS * sizeof *words) == 0) {
            return i;
        }
    }
    return (size_t)-1;
}

static int tj_add(TieredJit *h)
{
    if (tj_n == tj_cap) {
        size_t      nc = tj_cap ? tj_cap * 2 : 16;
        TieredJit **p  = realloc(tj_list, nc * sizeof *p);
        if (!p) {
            return -1;
        }
        tj_list = p;
        tj_cap  = nc;
    }
    tj_list[tj_n++] = h;
    return 0;
}

static void tj_forget(TieredJit *h)
{
    for (size_t i = 0; i < tj_n; i++) {
        if (tj_list[i] == h) {
            tj_list[i] = tj_list[--tj_n];
            return;
        }
    }
}

static void tj_unref(TieredJit *h)
{
    if (h->refcount > 0) {
        h->refcount--;
    }
    if (h->refcount == 0) {
        tj_forget(h);
        jit_free(&h->f);
        free(h->code);
        free(h->words);
        free(h);
    }
}

static int tj_advance(TieredJit *h, int to_tier)
{
    JitFunc next;
    jit_init(&next, h->code, h->count);
    size_t bytes = 0;
    if (tiered_emit(&next, to_tier, &bytes) != 0) {
        jit_free(&next);
        return -1;
    }
    jit_free(&h->f);
    h->f          = next;
    h->tier       = to_tier;
    h->code_bytes = bytes;
    return 0;
}

void *tieredjit_cache_lookup(const int64_t *words, size_t count)
{
    size_t i = tj_find(words, count);
    if (i == (size_t)-1) {
        return NULL;
    }
    tj_list[i]->refcount++;
    return tj_list[i];
}

void *tieredjit_compile(const int64_t *words, size_t count)
{
    if (count == 0) {
        return NULL;
    }
    void *hit = tieredjit_cache_lookup(words, count);
    if (hit) {
        return hit;
    }
    TieredJit *h = calloc(1, sizeof *h);
    if (!h) {
        return NULL;
    }
    h->code  = calloc(count, sizeof *h->code);
    h->words = malloc(count * TIEREDJIT_WORDS * sizeof *h->words);
    if (!h->code || !h->words) {
        free(h->code);
        free(h->words);
        free(h);
        return NULL;
    }
    decode_words(h->code, words, count);
    memcpy(h->words, words, count * TIEREDJIT_WORDS * sizeof *h->words);
    h->count    = count;
    h->refcount = 1;
    if (validate(h->code, count) != 0) {
        free(h->code);
        free(h->words);
        free(h);
        return NULL;
    }
    jit_init(&h->f, h->code, count);
    if (tj_advance(h, TIER_BASELINE) != 0 || tj_add(h) != 0) {
        jit_free(&h->f);
        free(h->code);
        free(h->words);
        free(h);
        return NULL;
    }
    return h;
}

int tieredjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    TieredJit *h = handle;
    if (!h) {
        return JIT_NOT_RUN;
    }
    JitCtx c  = {ctx[0], ctx[1], ctx[2], (void *)(intptr_t)ctx[3], NULL, ctx[4]};
    int    rc = jit_run(&h->f, regs, out, &c);
    ctx[0]    = c.reductions;
    return rc;
}

void *tieredjit_promote_copy(void *handle, int to_tier)
{
    TieredJit *src = handle;
    if (!src) {
        return NULL;
    }
    TieredJit *h = calloc(1, sizeof *h);
    if (!h) {
        return NULL;
    }
    h->code  = calloc(src->count, sizeof *h->code);
    h->words = malloc(src->count * TIEREDJIT_WORDS * sizeof *h->words);
    if (!h->code || !h->words) {
        free(h->code);
        free(h->words);
        free(h);
        return NULL;
    }
    memcpy(h->code, src->code, src->count * sizeof *h->code);
    memcpy(h->words, src->words, src->count * TIEREDJIT_WORDS * sizeof *h->words);
    h->count    = src->count;
    h->refcount = 1;
    jit_init(&h->f, h->code, h->count);
    if (tj_advance(h, to_tier) != 0) {
        jit_free(&h->f);
        free(h->code);
        free(h->words);
        free(h);
        return NULL;
    }
    return h;
}

int tieredjit_promote(void *handle)
{
    TieredJit *h = handle;
    if (!h) {
        return -1;
    }
    if (h->tier == TIER_BASELINE && !h->tier2_failed) {
        if (tj_advance(h, TIER_OPTIMIZED) != 0) {
            h->tier2_failed = 1;
        }
    }
    return h->tier;
}

int tieredjit_tier(void *handle)
{
    TieredJit *h = handle;
    return h ? h->tier : 0;
}

size_t tieredjit_code_bytes(void *handle)
{
    TieredJit *h = handle;
    return h ? h->code_bytes : 0;
}

void tieredjit_release(void *handle)
{
    if (handle) {
        tj_unref((TieredJit *)handle);
    }
}

#endif /* defined(__x86_64__) */
