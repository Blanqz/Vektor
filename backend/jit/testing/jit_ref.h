#ifndef VEKTOR_JIT_REF_H
#define VEKTOR_JIT_REF_H

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define REF_NREGS 6
#define REF_MAX_INSTR 24
#define REF_FIELDS 10

static int ref_failures __attribute__((unused)) = 0;

#define CHECK(cond)                                                                  \
    do {                                                                             \
        if (!(cond)) {                                                               \
            ref_failures++;                                                          \
            fprintf(stderr, "%s:%d: CHECK failed: %s\n", __FILE__, __LINE__, #cond); \
        }                                                                            \
    } while (0)

static uint64_t ref_rng = 1;

static inline uint64_t ref_rnd(void)
{
    ref_rng ^= ref_rng << 13;
    ref_rng ^= ref_rng >> 7;
    ref_rng ^= ref_rng << 17;
    return ref_rng;
}

static inline int ref_rint(int n)
{
    return (int)(ref_rnd() % (uint64_t)n);
}

static inline uint64_t ref_box(int64_t v)
{
    return ((uint64_t)v << 3) | JIT_TAG_INT;
}

static inline int64_t ref_rand_value(void)
{
    switch (ref_rint(6)) {
        case 0:
            return JIT_INT_MAX;
        case 1:
            return JIT_INT_MIN;
        case 2:
            return (1LL << 30) + ref_rint(3) - 1;
        case 3:
            return (1LL << 59) + ref_rint(3) - 1;
        case 4:
            return ref_rint(21) - 10;
        default:
            return (int64_t)(ref_rnd() % (1ULL << 40)) - (1LL << 39);
    }
}

static inline uint64_t ref_rand_word(void)
{
    switch (ref_rint(8)) {
        case 0:
            return JIT_TRUE;
        case 1:
            return JIT_FALSE;
        case 2:
            return 0x8000000000000002ULL;
        case 3:
            return 0x1000ULL << 3;
        default:
            return ref_box(ref_rand_value());
    }
}

static inline int ref_is_int(uint64_t w)
{
    return (w & 7) == JIT_TAG_INT;
}

static inline int64_t ref_val(uint64_t w)
{
    return (int64_t)w >> 3;
}

static inline int ref_fits(__int128 v)
{
    return v >= JIT_INT_MIN && v <= JIT_INT_MAX;
}

static inline int ref_cmp(JitCmp c, int64_t a, int64_t b)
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

static inline int ref_run(const JitInstr *code, size_t n, uint64_t *regs, uint64_t *out,
                          JitCtx *ctx)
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
                regs[in->dst] = ref_box(in->imm);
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
                regs[in->dst] = ref_box((int64_t)r);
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
                out[0] = in->src1 >= 0 ? regs[in->src1] : ref_box(0);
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

static inline void ref_gen_program(JitInstr *code, int n)
{
    for (int i = 0; i < n; i++) {
        JitInstr *in = &code[i];
        memset(in, 0, sizeof *in);
        in->dst       = ref_rint(REF_NREGS);
        in->src1      = ref_rint(REF_NREGS);
        in->src2      = ref_rint(REF_NREGS);
        in->safepoint = ref_rint(4) == 0;
        switch (ref_rint(12)) {
            case 0:
            case 1:
                in->op  = JOP_CONST;
                in->imm = ref_rand_value();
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
                in->cmp = (JitCmp)ref_rint(6);
                break;
            case 8:
                in->op        = JOP_BR;
                in->target    = ref_rint(n + 1);
                in->has_false = ref_rint(2);
                in->target_f  = ref_rint(n + 1);
                break;
            case 9:
                in->op     = JOP_JMP;
                in->target = ref_rint(n + 1);
                break;
            case 10:
                in->op        = JOP_SAFEPOINT;
                in->safepoint = 0;
                break;
            default:
                in->op   = JOP_RET;
                in->src1 = ref_rint(3) == 0 ? -1 : in->src1;
                break;
        }
        if (in->op == JOP_SAFEPOINT) {
            in->safepoint = 0;
        }
    }
    if (ref_rint(4) != 0) {
        code[n - 1].op   = JOP_RET;
        code[n - 1].src1 = ref_rint(REF_NREGS);
    }
}

static inline void ref_to_words(const JitInstr *code, size_t n, int64_t *w)
{
    for (size_t i = 0; i < n; i++) {
        int64_t *f = w + i * REF_FIELDS;
        f[0] = code[i].op;
        f[1] = code[i].dst;
        f[2] = code[i].src1;
        f[3] = code[i].src2;
        f[4] = code[i].imm;
        f[5] = code[i].cmp;
        f[6] = code[i].target;
        f[7] = code[i].has_false;
        f[8] = code[i].target_f;
        f[9] = code[i].safepoint;
    }
}

typedef void *(*RefCompileFn)(const int64_t *words, size_t count);
typedef int (*RefRunFn)(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
typedef void (*RefReleaseFn)(void *handle);
typedef int (*RefPrepFn)(void *handle);

typedef struct {
    const char   *name;
    RefCompileFn  compile;
    RefRunFn      run;
    RefReleaseFn  release;
    RefPrepFn     prep;
} RefVariant;

static inline long ref_fuzz(const RefVariant *v, long iterations, uint64_t seed)
{
    ref_rng = seed ? seed : 1;
    long bad = 0, compiled = 0, returned = 0, deopted = 0;
    for (long it = 0; it < iterations; it++) {
        int n = 1 + ref_rint(REF_MAX_INSTR);
        JitInstr code[REF_MAX_INSTR];
        ref_gen_program(code, n);
        int64_t words[REF_MAX_INSTR * REF_FIELDS];
        ref_to_words(code, (size_t)n, words);

        void *h = v->compile(words, (size_t)n);
        if (!h) {
            bad++;
            continue;
        }
        if (v->prep && v->prep(h) != 0) {
            bad++;
            v->release(h);
            continue;
        }
        compiled++;

        uint64_t init[REF_NREGS];
        for (int r = 0; r < REF_NREGS; r++) {
            init[r] = ref_rand_word();
        }
        int64_t red   = ref_rint(3) == 0 ? ref_rint(4) : ref_rint(40);
        int64_t gc    = ref_rint(4) == 0;
        int64_t start = ref_rint(n + 1);

        uint64_t regs_v[REF_NREGS], regs_r[REF_NREGS];
        uint64_t out_v[2] = {0}, out_r[2] = {0};
        memcpy(regs_v, init, sizeof init);
        memcpy(regs_r, init, sizeof init);
        int64_t ctx_v[5] = {red, gc, start, 0, 0};
        JitCtx  ctx_r    = {red, gc, start};

        int rv = v->run(h, regs_v, out_v, ctx_v);
        int rr = ref_run(code, (size_t)n, regs_r, out_r, &ctx_r);

        int same = rv == rr && out_v[0] == out_r[0] && ctx_v[0] == ctx_r.reductions &&
                   memcmp(regs_v, regs_r, sizeof regs_v) == 0;
        if (rr == JIT_RETURNED) {
            returned++;
        } else if (rr == JIT_DEOPT) {
            deopted++;
        }
        if (!same) {
            if (bad < 3) {
                fprintf(stderr,
                        "%s MISMATCH it=%ld n=%d start=%lld: variant rc=%d out=%llu red=%lld,"
                        " reference rc=%d out=%llu red=%lld\n",
                        v->name, it, n, (long long)start, rv,
                        (unsigned long long)out_v[0], (long long)ctx_v[0], rr,
                        (unsigned long long)out_r[0], (long long)ctx_r.reductions);
            }
            bad++;
        }
        v->release(h);
    }
    printf("fuzz %-8s: %ld programs, %ld compiled, %ld returned, %ld deopted, %ld bad\n",
           v->name, iterations, compiled, returned, deopted, bad);
    return bad;
}

static inline void ref_const_program(int64_t *w, int64_t k)
{
    JitInstr code[2];
    memset(code, 0, sizeof code);
    code[0].op  = JOP_CONST;
    code[0].dst = 0;
    code[0].imm = k;
    code[1].op   = JOP_RET;
    code[1].src1 = 0;
    ref_to_words(code, 2, w);
}

#endif
