

#include "jit_template.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define NREGS 6

static uint64_t box(int64_t v)
{
    return ((uint64_t)v << 3) | JIT_TAG_INT;
}

static uint64_t rng_state = 1;
static uint64_t rnd(void)
{
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 7;
    rng_state ^= rng_state << 17;
    return rng_state;
}
static int rint_(int n)
{
    return (int)(rnd() % (uint64_t)n);
}

static int64_t rand_value(void)
{
    switch (rint_(6)) {
        case 0:
            return JIT_INT_MAX;
        case 1:
            return JIT_INT_MIN;
        case 2:
            return (1LL << 30) + rint_(3) - 1;
        case 3:
            return (1LL << 59) + rint_(3) - 1;
        case 4:
            return rint_(21) - 10;
        default:
            return (int64_t)(rnd() % (1ULL << 40)) - (1LL << 39);
    }
}

static uint64_t rand_word(void)
{
    switch (rint_(8)) {
        case 0:
            return JIT_TRUE;
        case 1:
            return JIT_FALSE;
        case 2:
            return 0x8000000000000002ULL;
        case 3:
            return 0x1000ULL << 3;
        default:
            return box(rand_value());
    }
}

static int ref_is_int(uint64_t w)
{
    return (w & 7) == JIT_TAG_INT;
}
static int64_t ref_val(uint64_t w)
{
    return (int64_t)w >> 3;
}
static int ref_fits(__int128 v)
{
    return v >= JIT_INT_MIN && v <= JIT_INT_MAX;
}

static int ref_cmp(JitCmp c, int64_t a, int64_t b)
{
    switch (c) {
        case JCMP_EQ:
            return a == b;
        case JCMP_NE:
            return a != b;
        case JCMP_LT:
            return a < b;
        case JCMP_LE:
            return a <= b;
        case JCMP_GT:
            return a > b;
        case JCMP_GE:
            return a >= b;
    }
    return 0;
}

static int ref_run(const JitInstr *code, size_t n, uint64_t *regs, uint64_t *out, JitCtx *ctx)
{
    size_t pc = (size_t)ctx->start;
    for (;;) {
        if (pc >= n) {
            out[0] = n;
            return JIT_DEOPT;
        }
        const JitInstr *in = &code[pc];
        if (in->safepoint || in->op == JOP_SAFEPOINT) {
            if (ctx->gc_pending) {
                out[0] = pc;
                return JIT_DEOPT;
            }
        }
        if (ctx->reductions <= 0) {
            out[0] = pc;
            return JIT_DEOPT;
        }
        if (in->op != JOP_SAFEPOINT) {
            ctx->reductions--;
        }

        switch (in->op) {
            case JOP_CONST:
                regs[in->dst] = box(in->imm);
                break;
            case JOP_MOVE:
                regs[in->dst] = regs[in->src1];
                break;
            case JOP_ADD_INT:
            case JOP_SUB_INT:
            case JOP_MUL_INT: {
                uint64_t a = regs[in->src1], b = regs[in->src2];
                if (!ref_is_int(a) || !ref_is_int(b)) {
                    goto refund;
                }
                __int128 r;
                if (in->op == JOP_ADD_INT) {
                    r = (__int128)ref_val(a) + ref_val(b);
                } else if (in->op == JOP_SUB_INT) {
                    r = (__int128)ref_val(a) - ref_val(b);
                } else {
                    r = (__int128)ref_val(a) * ref_val(b);
                }
                if (!ref_fits(r)) {
                    goto refund;
                }
                regs[in->dst] = box((int64_t)r);
                break;
            }
            case JOP_ICMP: {
                uint64_t a = regs[in->src1], b = regs[in->src2];
                if (!ref_is_int(a) || !ref_is_int(b)) {
                    goto refund;
                }
                regs[in->dst] = ref_cmp(in->cmp, ref_val(a), ref_val(b)) ? JIT_TRUE : JIT_FALSE;
                break;
            }
            case JOP_BR: {
                uint64_t c = regs[in->src1];
                if (c == JIT_TRUE) {
                    pc = (size_t)in->target;
                    continue;
                }
                if (c != JIT_FALSE) {
                    goto refund;
                }
                pc = in->has_false ? (size_t)in->target_f : pc + 1;
                continue;
            }
            case JOP_JMP:
                pc = (size_t)in->target;
                continue;
            case JOP_RET:
                out[0] = in->src1 >= 0 ? regs[in->src1] : box(0);
                return JIT_RETURNED;
            case JOP_SAFEPOINT:
            case JOP_LABEL:
                break;
            default:
                return -999;
        }
        pc++;
        continue;
refund:
        ctx->reductions++;
        out[0] = pc;
        return JIT_DEOPT;
    }
}

static int gen_program(JitInstr *code, int n)
{
    for (int i = 0; i < n; i++) {
        JitInstr *in = &code[i];
        memset(in, 0, sizeof *in);
        in->dst       = rint_(NREGS);
        in->src1      = rint_(NREGS);
        in->src2      = rint_(NREGS);
        in->safepoint = rint_(4) == 0;
        switch (rint_(12)) {
            case 0:
            case 1:
                in->op  = JOP_CONST;
                in->imm = rand_value();
                break;
            case 2:
                in->op = JOP_MOVE;
                break;
            case 3:
                in->op = JOP_ADD_INT;
                break;
            case 4:
                in->op = JOP_SUB_INT;
                break;
            case 5:
                in->op = JOP_MUL_INT;
                break;
            case 6:
            case 7:
                in->op  = JOP_ICMP;
                in->cmp = (JitCmp)rint_(6);
                break;
            case 8:
                in->op        = JOP_BR;
                in->target    = rint_(n + 1);
                in->has_false = rint_(2);
                in->target_f  = rint_(n + 1);
                break;
            case 9:
                in->op     = JOP_JMP;
                in->target = rint_(n + 1);
                break;
            case 10:
                in->op        = JOP_SAFEPOINT;
                in->safepoint = 0;
                break;
            default:
                in->op   = JOP_RET;
                in->src1 = rint_(3) == 0 ? -1 : in->src1;
                break;
        }
        if (in->op == JOP_SAFEPOINT) {
            in->safepoint = 0;
        }
    }

    if (rint_(4) != 0) {
        code[n - 1].op   = JOP_RET;
        code[n - 1].src1 = rint_(NREGS);
    }
    return 0;
}

int main(int argc, char **argv)
{
    long iterations = argc > 1 ? atol(argv[1]) : 20000;
    rng_state       = argc > 2 ? strtoull(argv[2], NULL, 10) : 0x9E3779B97F4A7C15ULL;
    if (rng_state == 0) {
        rng_state = 1;
    }

    long compiled = 0, mismatches = 0, outcomes[3] = {0, 0, 0};
    for (long it = 0; it < iterations; it++) {
        int      n = 1 + rint_(24);
        JitInstr code[24];
        gen_program(code, n);

        JitFunc f;
        jit_init(&f, code, (size_t)n);
        if (jit_compile(&f) != 0) {
            jit_free(&f);
            continue;
        }
        compiled++;

        uint64_t init[NREGS];
        for (int r = 0; r < NREGS; r++) {
            init[r] = rand_word();
        }
        int64_t red   = rint_(3) == 0 ? rint_(4) : rint_(40);
        int64_t gc    = rint_(4) == 0;
        int64_t start = rint_(n + 1);

        uint64_t regs_j[NREGS], regs_r[NREGS], out_j[2] = {0}, out_r[2] = {0};
        memcpy(regs_j, init, sizeof init);
        memcpy(regs_r, init, sizeof init);
        JitCtx cj = {red, gc, start}, cr = {red, gc, start};

        int rj = jit_run(&f, regs_j, out_j, &cj);
        int rr = ref_run(code, (size_t)n, regs_r, out_r, &cr);

        int same = rj == rr && out_j[0] == out_r[0] && cj.reductions == cr.reductions &&
                   memcmp(regs_j, regs_r, sizeof regs_j) == 0;
        if (rj == JIT_RETURNED) {
            outcomes[0]++;
        } else if (rj == JIT_DEOPT) {
            outcomes[1]++;
        }
        if (!same) {
            if (mismatches < 5) {
                fprintf(stderr,
                        "MISMATCH it=%ld n=%d start=%lld red=%lld gc=%lld\n",
                        it,
                        n,
                        (long long)start,
                        (long long)red,
                        (long long)gc);
                fprintf(stderr,
                        "  jit: rc=%d out=%llu red=%lld\n",
                        rj,
                        (unsigned long long)out_j[0],
                        (long long)cj.reductions);
                fprintf(stderr,
                        "  ref: rc=%d out=%llu red=%lld\n",
                        rr,
                        (unsigned long long)out_r[0],
                        (long long)cr.reductions);
                for (int i = 0; i < n; i++) {
                    fprintf(
                        stderr,
                        "  [%d] op=%d dst=%d s1=%d s2=%d imm=%lld cmp=%d t=%d hf=%d tf=%d sp=%d\n",
                        i,
                        code[i].op,
                        code[i].dst,
                        code[i].src1,
                        code[i].src2,
                        (long long)code[i].imm,
                        code[i].cmp,
                        code[i].target,
                        code[i].has_false,
                        code[i].target_f,
                        code[i].safepoint);
                }
            }
            mismatches++;
        }
        jit_free(&f);
    }
    printf("%ld programs, %ld compiled, %ld returned, %ld deopted, %ld mismatches\n",
           iterations,
           compiled,
           outcomes[0],
           outcomes[1],
           mismatches);
    return mismatches ? 1 : 0;
}
