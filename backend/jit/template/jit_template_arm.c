#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#if !defined(_WIN32)
#include <sys/mman.h>
#endif

#include "jit_template.h"
#include "jit_store.h"

#if defined(__aarch64__) || defined(__arm__)

#define JIT_SUPPORTED 1

typedef struct {
    uint8_t *data;
    size_t   len, cap;
    int      failed;
} ArmBuf;

static void arm_buf_byte(ArmBuf *b, uint8_t v)
{
    if (b->len == b->cap) {
        size_t nc = b->cap ? b->cap * 2 : 256;
        uint8_t *p = realloc(b->data, nc);
        if (!p) { b->failed = 1; return; }
        b->data = p; b->cap = nc;
    }
    b->data[b->len++] = v;
}

static void arm_buf_u32(ArmBuf *b, uint32_t v)
{
    for (int i = 0; i < 4; i++) arm_buf_byte(b, (uint8_t)(v >> (8 * i)));
}

static void arm_buf_u64(ArmBuf *b, uint64_t v)
{
    for (int i = 0; i < 8; i++) arm_buf_byte(b, (uint8_t)(v >> (8 * i)));
}

#define ARM_EMIT(b, ...) do { const uint8_t _c[] = {__VA_ARGS__}; \
    for (size_t _i = 0; _i < sizeof(_c); _i++) arm_buf_byte(b, _c[_i]); } while(0)

/* x0 = ctx (JitCtx*) */
/* x1 = regs (uint64_t*) */
/* x2 = out (uint64_t*) */
/* x3-x18 = scratch */

static void arm_movz_movk(ArmBuf *b, int rd, uint64_t imm)
{
    for (int i = 0; i < 4; i++) {
        uint16_t part = (uint16_t)((imm >> (i * 16)) & 0xFFFF);
        if (part || i == 3) {
            /* MOVZ Rd, #imm, LSL #(i*16) */
            uint32_t insn = 0x52800000 | (part << 5) | (i << 21) | rd;
            ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                     (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
        }
    }
}

/* LDR tmp, [x1, #src*8] */
static void arm_ld_reg(ArmBuf *b, int tmp, int src)
{
    uint32_t insn = 0xF8400000 | (tmp << 5) | (src << 12) | 1;
    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
}

/* STR tmp, [x1, #dst*8] */
static void arm_st_reg(ArmBuf *b, int tmp, int dst)
{
    uint32_t insn = 0xF8000000 | (tmp << 5) | (dst << 12) | 1;
    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
}

/* LDR tmp, [x0, #40] (self_word) */
static void arm_ld_self(ArmBuf *b, int tmp)
{
    uint32_t insn = 0xF8400000 | (tmp << 5) | (0 << 12) | 40;
    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
}

/* Call helper via MOV x16, #addr; BLR x16 */
static void arm_call_helper(ArmBuf *b, void *func)
{
    uintptr_t addr = (uintptr_t)func;
    arm_movz_movk(b, 16, addr);
    uint32_t insn = 0xD63F0000 | (16 << 5); /* BLR x16 */
    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
}

typedef struct {
    size_t *entry;
    size_t *pre;
    int     count;
    int     cap;
} ArmFixups;

static void arm_fixup_add(ArmFixups *fx, size_t pos, int is_deopt, int index)
{
    if (fx->count >= fx->cap) {
        int nc = fx->cap ? fx->cap * 2 : 64;
        fx->entry = realloc(fx->entry, nc * sizeof(size_t));
        fx->pre   = realloc(fx->pre, nc * sizeof(size_t));
        fx->cap = nc;
    }
    fx->entry[fx->count] = pos;
    fx->pre[fx->count]   = (size_t)index;
    fx->count++;
}

static int arm_emit_cbranch(ArmBuf *b, uint32_t cond)
{
    /* B.<cond> #imm26 */
    uint32_t insn = 0x54000000 | cond;
    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
    return (int)(b->len - 4);
}

static int arm_emit_ubranch(ArmBuf *b)
{
    /* B #imm26 */
    uint32_t insn = 0x14000000;
    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
    return (int)(b->len - 4);
}

static void arm_fix_branch(ArmBuf *b, size_t pos, size_t target)
{
    int32_t rel = (int32_t)((int64_t)target - (int64_t)(pos + 4));
    int32_t imm26 = rel / 4;
    uint32_t u = (uint32_t)imm26 & 0x3FFFFFF;
    for (int j = 0; j < 4; j++) {
        b->data[pos + j] = (uint8_t)(u >> (8 * j));
    }
}

typedef struct {
    size_t *entry;
    size_t *pre;
    int     count;
    int     cap;
} ArmFixups;

static void arm_fixup_add(ArmFixups *fx, size_t pos, int is_deopt, int index)
{
    if (fx->count >= fx->cap) {
        int nc = fx->cap ? fx->cap * 2 : 64;
        fx->entry = realloc(fx->entry, nc * sizeof(size_t));
        fx->pre   = realloc(fx->pre, nc * sizeof(size_t));
        fx->cap = nc;
    }
    fx->entry[fx->count] = pos;
    fx->pre[fx->count]   = (size_t)index;
    fx->count++;
}

static int arm_codegen(const JitInstr *code, size_t n, ArmBuf *b, int tier)
{
    size_t *entry = malloc(sizeof *entry * (n + 1));
    size_t *pre   = malloc(sizeof *pre * (n + 1));
    ArmFixups fx = {NULL, 0, 0};
    if (!entry || !pre) { free(entry); free(pre); return -1; }

    /* STP x29, x30, [sp, #-16]! */
    ARM_EMIT(b, 0xFD, 0x7B, 0xBF, 0xA9);
    /* STP x19, x20, [sp, #16] */
    ARM_EMIT(b, 0xFD, 0x03, 0x00, 0xA9);
    /* MOV x29, sp */
    ARM_EMIT(b, 0x01, 0x00, 0x00, 0x91);
    /* MOV x19, x1 (save regs pointer) */
    ARM_EMIT(b, 0x01, 0x13, 0x00, 0xAA);

    for (size_t i = 0; i < n; i++) {
        const JitInstr *in = &code[i];
        int idx = (int)i;
        pre[i] = b->len;

        switch (in->op) {
            case JOP_CONST: {
                uint64_t w = ((uint64_t)in->imm << 3) | JIT_TAG_INT;
                int tmp = 16;
                arm_movz_movk(b, tmp, w);
                /* STR tmp, [x19, #dst*8] */
                uint32_t insn = 0xF8000000 | (tmp << 5) | (in->dst << 12) | 1;
                ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                         (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                break;
            }
            case JOP_MOVE: {
                int tmp = 16;
                arm_ld_reg(b, tmp, in->src1);
                arm_st_reg(b, tmp, in->dst);
                break;
            }
            case JOP_ADD_INT: {
                int t1 = 16, t2 = 17;
                arm_ld_reg(b, t1, in->src1);
                arm_ld_reg(b, t2, in->src2);
                /* SRA t1, t1, #3 (untag) */
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t2 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* ADD t1, t1, t2 */
                {
                    uint32_t insn = 0x8B000000 | (t2 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* SLL t1, t1, #3 (retag) */
                {
                    uint32_t insn = 0x13000000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* ORR t1, t1, #1 (tag as int) */
                {
                    uint32_t insn = 0x32000000 | (1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                arm_st_reg(b, t1, in->dst);
                break;
            }
            case JOP_SUB_INT: {
                int t1 = 16, t2 = 17;
                arm_ld_reg(b, t1, in->src1);
                arm_ld_reg(b, t2, in->src2);
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t2 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* SUB t1, t1, t2 */
                {
                    uint32_t insn = 0x4B000000 | (t2 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0x13000000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0x32000000 | (1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                arm_st_reg(b, t1, in->dst);
                break;
            }
            case JOP_MUL_INT: {
                int t1 = 16, t2 = 17;
                arm_ld_reg(b, t1, in->src1);
                arm_ld_reg(b, t2, in->src2);
                /* SRA t1, t1, #3 */
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t2 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* MUL t1, t1, t2 */
                {
                    uint32_t insn = 0x1B000000 | (t2 << 5) | (t1 << 10) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* SLL t1, t1, #3 */
                {
                    uint32_t insn = 0x13000000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* ORR t1, t1, #1 */
                {
                    uint32_t insn = 0x32000000 | (1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                arm_st_reg(b, t1, in->dst);
                break;
            }
            case JOP_DIV_INT: {
                int t1 = 16, t2 = 17, t3 = 18;
                arm_ld_reg(b, t1, in->src1);
                arm_ld_reg(b, t2, in->src2);
                /* SRA t1, t1, #3 */
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t2 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* CMP t2, #0 */
                {
                    uint32_t insn = 0x6B000000 | (0 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* B.EQ deopt */
                {
                    uint32_t insn = 0x54000000 | (ARM_COND_EQ << 0);
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 2, idx);
                }
                /* SDIV t1, t1, t2 */
                {
                    uint32_t insn = 0x1AC00000 | (t2 << 5) | (t1 << 10) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* SLL t1, t1, #3 */
                {
                    uint32_t insn = 0x13000000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* ORR t1, t1, #1 */
                {
                    uint32_t insn = 0x32000000 | (1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                arm_st_reg(b, t1, in->dst);
                break;
            }
            case JOP_MOD_INT: {
                int t1 = 16, t2 = 17, t3 = 18;
                arm_ld_reg(b, t1, in->src1);
                arm_ld_reg(b, t2, in->src2);
                /* SRA t1, t1, #3 */
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t2 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* CMP t2, #0 */
                {
                    uint32_t insn = 0x6B000000 | (0 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* B.EQ deopt */
                {
                    uint32_t insn = 0x54000000 | (ARM_COND_EQ << 0);
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 2, idx);
                }
                /* SDIV t3, t1, t2 */
                {
                    uint32_t insn = 0x1AC00000 | (t2 << 5) | (t1 << 10) | t3;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* MSUB t1, t3, t2, t1 (t1 = t1 - t3*t2) */
                {
                    uint32_t insn = 0x1B000000 | (t3 << 10) | (t2 << 5) | t1;
                    insn |= (1 << 31); /* MSUB variant */
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* SLL t1, t1, #3 */
                {
                    uint32_t insn = 0x13000000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* ORR t1, t1, #1 */
                {
                    uint32_t insn = 0x32000000 | (1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                arm_st_reg(b, t1, in->dst);
                break;
            }
            case JOP_ICMP: {
                int t1 = 16, t2 = 17;
                arm_ld_reg(b, t1, in->src1);
                arm_ld_reg(b, t2, in->src2);
                /* SRA t1, t1, #3 */
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t2 << 5) | t2;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* CMP t1, t2 */
                {
                    uint32_t insn = 0x6B000000 | (t2 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* CSINC t1, xzr, xzr, <cond> */
                uint32_t cond = 0;
                switch (in->cmp) {
                    case JCMP_EQ: cond = ARM_COND_EQ; break;
                    case JCMP_NE: cond = ARM_COND_NE; break;
                    case JCMP_LT: cond = ARM_COND_LT; break;
                    case JCMP_LE: cond = ARM_COND_LE; break;
                    case JCMP_GT: cond = ARM_COND_GT; break;
                    case JCMP_GE: cond = ARM_COND_GE; break;
                }
                {
                    uint32_t insn = 0x1AC00000 | (cond << 12) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* SLL t1, t1, #3 */
                {
                    uint32_t insn = 0x13000000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* ORR t1, t1, #2 (tag as bool) */
                {
                    uint32_t insn = 0x32000000 | (2 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                arm_st_reg(b, t1, in->dst);
                break;
            }
            case JOP_BR: {
                int t1 = 16;
                arm_ld_reg(b, t1, in->src1);
                /* SRA t1, t1, #3 */
                {
                    uint32_t insn = 0xD3400000 | (3 << 10) | (t1 << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* CMP t1, #JIT_TRUE */
                {
                    uint32_t insn = 0x6B000000 | (JIT_TRUE << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* B.EQ target */
                {
                    uint32_t insn = 0x54000000 | (ARM_COND_EQ << 0);
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 0, in->target);
                }
                /* CMP t1, #JIT_FALSE */
                {
                    uint32_t insn = 0x6B000000 | (JIT_FALSE << 5) | t1;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* B.NE target */
                {
                    uint32_t insn = 0x54000000 | (ARM_COND_NE << 0);
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 0, in->target);
                }
                if (in->has_false) {
                    /* B target_f */
                    {
                        uint32_t insn = 0x14000000;
                        ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                                 (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                        arm_fixup_add(&fx, b->len - 4, 0, in->target_f);
                    }
                }
                break;
            }
            case JOP_JMP:
                {
                    uint32_t insn = 0x14000000;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 0, in->target);
                }
                break;
            case JOP_LABEL:
            case JOP_SAFEPOINT:
                break;
            case JOP_CONST_BOOL: {
                int tmp = 16;
                uint64_t val = in->imm ? JIT_TRUE : JIT_FALSE;
                arm_movz_movk(b, tmp, val);
                arm_st_reg(b, tmp, in->dst);
                break;
            }
            case JOP_CONST_NONE: {
                int tmp = 16;
                arm_movz_movk(b, tmp, JIT_NONE_WORD);
                arm_st_reg(b, tmp, in->dst);
                break;
            }
            case JOP_SELF: {
                int tmp = 16;
                arm_ld_self(b, tmp);
                arm_st_reg(b, tmp, in->dst);
                break;
            }
            case JOP_DEOPT:
                {
                    uint32_t insn = 0x14000000;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 2, idx);
                }
                break;
            case JOP_CALL: {
                arm_movz_movk(b, 1, (uint64_t)in->imm);
                ARM_EMIT(b, 0x01, 0x13, 0x02, 0xAA); /* MOV x2, x19 */
                ARM_EMIT(b, 0x02, 0x23, 0x03, 0xAA); /* MOV x3, x2 */
                arm_call_helper(b, (void *)(uintptr_t)jit_call);
                /* CMP x0, #UINT64_MAX */
                arm_movz_movk(b, 16, 0xFFFFFFFFFFFFFFFFULL);
                {
                    uint32_t insn2 = 0x6B000000 | (0 << 5) | 16;
                    ARM_EMIT(b, (uint8_t)(insn2 & 0xFF), (uint8_t)((insn2 >> 8) & 0xFF),
                             (uint8_t)((insn2 >> 16) & 0xFF), (uint8_t)((insn2 >> 24) & 0xFF));
                }
                /* B.NE deopt */
                {
                    uint32_t insn = 0x54000000 | (ARM_COND_NE << 0);
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 2, idx);
                }
                arm_st_reg(b, 0, in->dst);
                break;
            }
            case JOP_CONST_FLOAT:
            case JOP_ADD_FLOAT:
            case JOP_SUB_FLOAT:
            case JOP_MUL_FLOAT:
            case JOP_DIV_FLOAT:
            case JOP_FUNC_REF:
            case JOP_OBJECT:
                arm_movz_movk(b, 1, (uint64_t)idx);
                ARM_EMIT(b, 0x01, 0x13, 0x02, 0xAA); /* MOV x2, x19 */
                arm_call_helper(b, (void *)(uintptr_t)jit_rt_step);
                /* CMP x0, #0 */
                {
                    uint32_t insn = 0x6B000000 | (0 << 5) | 0;
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                }
                /* CBNZ x0, deopt */
                {
                    uint32_t insn = 0xB4000000 | (ARM_COND_NE << 0) | (0 << 5);
                    ARM_EMIT(b, (uint8_t)(insn & 0xFF), (uint8_t)((insn >> 8) & 0xFF),
                             (uint8_t)((insn >> 16) & 0xFF), (uint8_t)((insn >> 24) & 0xFF));
                    arm_fixup_add(&fx, b->len - 4, 2, idx);
                }
                arm_st_reg(b, 0, in->dst);
                break;
            default:
                break;
        }
    }

    entry[n] = b->len;

    for (int k = 0; k < fx.count; k++) {
        size_t target = entry[fx.pre[k]];
        size_t pos = fx.entry[k];
        arm_fix_branch(b, pos, target);
    }

    free(entry);
    free(pre);
    return b->failed ? -1 : 0;
}

#if JIT_SUPPORTED
static int arm_install(JitFunc *f, const uint8_t *code, size_t len)
{
#ifdef _WIN32
    void *mem = VirtualAlloc(NULL, len, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!mem) return -1;
    memcpy(mem, code, len);
    DWORD old;
    if (!VirtualProtect(mem, len, PAGE_EXECUTE_READ, &old)) {
        VirtualFree(mem, 0, MEM_RELEASE);
        return -1;
    }
    f->mem = mem;
    f->mem_size = len;
    return 0;
#else
    size_t pagesz = 4096;
    size_t aligned = (len + pagesz - 1) & ~(pagesz - 1);
    uint8_t *mem = mmap(NULL, aligned, PROT_READ | PROT_WRITE,
                        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (mem == MAP_FAILED) return -1;
    memcpy(mem, code, len);
    if (mprotect(mem, aligned, PROT_READ | PROT_EXEC) != 0) {
        munmap(mem, aligned);
        return -1;
    }
    f->mem = mem;
    f->mem_size = aligned;
    return 0;
#endif
}
#endif

static void arm_uninstall(JitFunc *f)
{
#ifdef _WIN32
    if (f->mem) {
        VirtualFree(f->mem, 0, MEM_RELEASE);
        f->mem = NULL;
        f->mem_size = 0;
    }
#else
    if (f->mem) {
        munmap(f->mem, f->mem_size);
        f->mem = NULL;
        f->mem_size = 0;
    }
#endif
}

static int arm_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx_arr)
{
    typedef int (*ArmEntry)(uint64_t *regs, uint64_t *out, int64_t *ctx);
    ArmEntry entry = (ArmEntry)handle;
    return entry(regs, out, ctx_arr);
}

int jit_compile(JitFunc *f)
{
#if JIT_SUPPORTED
    if (f->mem) return 0;
    if (validate(f->code, f->count) != 0) return -1;

    ArmBuf b = {NULL, 0, 0, 0};
    if (arm_codegen(f->code, f->count, &b, 1) != 0) {
        free(b.data);
        return -1;
    }

    int rc = arm_install(f, b.data, b.len);
    free(b.data);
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
    return arm_run(f->mem, regs, out, ctx_arr);
}

int jit_execute(JitFunc *f, uint64_t *regs, uint64_t *out)
{
    if (jitstore_state(f->store) == JITSTORE_REJECTED) return JIT_NOT_RUN;
    if (jitstore_state(f->store) == JITSTORE_COLD) {
        if (f->calls < JIT_THRESHOLD) f->calls++;
        if (f->calls < JIT_THRESHOLD) return JIT_NOT_RUN;
        if (jit_compile(f) != 0) { jitstore_reject(f->store); return JIT_NOT_RUN; }
    }
    JitCtx ctx = {(int64_t)1 << 61, 0, 0};
    return jit_run(f, regs, out, &ctx);
}

void jit_init(JitFunc *f, const JitInstr *code, size_t count)
{
    memset(f, 0, sizeof *f);
    f->code = code;
    f->count = count;
    f->state = JIT_COLD;
}

void jit_free(JitFunc *f)
{
    arm_uninstall(f);
    f->mem = NULL;
    f->entry = NULL;
    f->state = JIT_COLD;
}

int jitstore_compile(JitStoreSlot *s, const int64_t *words, size_t count)
{
    (void)s; (void)words; (void)count;
    return -1;
}

void jitstore_reject(JitStoreSlot *s)
{
    (void)s;
}

int jitstore_promote(JitStoreSlot *s)
{
    (void)s;
    return 0;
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
            case JOP_SELF:
            case JOP_DEOPT:
            case JOP_CALL:
            case JOP_CONST_FLOAT:
            case JOP_ADD_FLOAT:
            case JOP_SUB_FLOAT:
            case JOP_MUL_FLOAT:
            case JOP_DIV_FLOAT:
            case JOP_FUNC_REF:
            case JOP_OBJECT:
                break;
            default:
                return -1;
        }
    }
    return 0;
}

#endif /* __aarch64__ || __arm__ */
