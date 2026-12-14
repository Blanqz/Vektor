#include "jit_tiered.h"

#include <string.h>

#include "../testing/jit_ref.h"

static int run_handle(void *h, uint64_t *regs, uint64_t *out, int64_t red, int64_t start)
{
    int64_t ctx[5] = {red, 0, start, 0, 0};
    int     rc     = tieredjit_run(h, regs, out, ctx);
    return rc;
}

static void test_tier_progression(void)
{
    int64_t w[2 * TIEREDJIT_WORDS];
    ref_const_program(w, 9);
    void *h = tieredjit_compile(w, 2);
    CHECK(h != NULL && tieredjit_tier(h) == 1);

    for (unsigned call = 1; call <= TIERED_TIER2_CALLS; call++) {
        uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
        if (call == TIERED_TIER2_CALLS) {
            CHECK(tieredjit_promote(h) == 2);
        }
        int rc = run_handle(h, regs, out, 1LL << 30, 0);
        CHECK(rc == JIT_RETURNED);
        CHECK(out[0] == ref_box(9));
        CHECK(tieredjit_tier(h) == (call < TIERED_TIER2_CALLS ? 1 : 2));
    }
    tieredjit_release(h);
}

static void test_resumptions_do_not_count(void)
{
    int64_t w[2 * TIEREDJIT_WORDS];
    ref_const_program(w, 3);
    void *h = tieredjit_compile(w, 2);
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    for (int i = 0; i < 2 * TIERED_TIER2_CALLS; i++) {
        CHECK(run_handle(h, regs, out, 1LL << 30, 1) == JIT_RETURNED);
    }
    CHECK(tieredjit_tier(h) == 1);
    tieredjit_release(h);
}

static void test_promote_steps_through_tiers(void)
{
    int64_t w[2 * TIEREDJIT_WORDS];
    ref_const_program(w, 8);
    void *h = tieredjit_compile(w, 2);
    CHECK(tieredjit_tier(h) == 1);
    CHECK(tieredjit_promote(h) == 2);
    CHECK(tieredjit_promote(h) == 2);

    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    CHECK(run_handle(h, regs, out, 1LL << 30, 0) == JIT_RETURNED && out[0] == ref_box(8));
    tieredjit_release(h);
}

static void test_tier2_code_differs_from_tier1(void)
{
    int64_t w[11 * TIEREDJIT_WORDS];
    JitInstr code[12];
    memset(code, 0, sizeof code);
    code[0].op = JOP_CONST; code[0].dst = 0; code[0].imm = 1;
    code[1].op = JOP_CONST; code[1].dst = 1; code[1].imm = 2;
    for (int i = 2; i < 10; i++) {
        code[i].op   = i % 2 ? JOP_SUB_INT : JOP_ADD_INT;
        code[i].dst  = (i % 3);
        code[i].src1 = (i + 1) % 3;
        code[i].src2 = (i + 2) % 3;
    }
    code[10].op = JOP_RET;
    code[10].src1 = 2;
    code[11].op = JOP_RET;
    ref_to_words(code, 11, w);

    void *h = tieredjit_compile(w, 11);
    size_t bytes1 = tieredjit_code_bytes(h);
    tieredjit_promote(h);
    size_t bytes2 = tieredjit_code_bytes(h);
    printf("tiered code size, 11-instruction arithmetic chain: tier 1 %zu bytes, tier 2 %zu bytes\n",
           bytes1, bytes2);
    CHECK(bytes1 > 0 && bytes2 > 0 && bytes1 != bytes2);
    tieredjit_release(h);
}

static void test_chain_entry_still_checks_operands(void)
{
    JitInstr code[5];
    memset(code, 0, sizeof code);
    code[0].op = JOP_CONST; code[0].dst = 0; code[0].imm = 1;
    code[1].op = JOP_CONST; code[1].dst = 1; code[1].imm = 2;
    code[2].op = JOP_ADD_INT; code[2].dst = 2; code[2].src1 = 0; code[2].src2 = 1;
    code[3].op = JOP_ADD_INT; code[3].dst = 3; code[3].src1 = 2; code[3].src2 = 0;
    code[4].op = JOP_RET; code[4].src1 = 3;
    int64_t w[5 * TIEREDJIT_WORDS];
    ref_to_words(code, 5, w);

    for (int tier = 1; tier <= 2; tier++) {
        void *h = tieredjit_compile(w, 5);
        CHECK(tieredjit_tier(h) == 1);
        if (tier == 2) {
            CHECK(tieredjit_promote(h) == 2);
        }
        uint64_t regs_v[REF_NREGS] = {0}, out_v[2] = {0};
        regs_v[2] = JIT_TRUE;
        uint64_t regs_r[REF_NREGS] = {0}, out_r[2] = {0};
        regs_r[2] = JIT_TRUE;
        int64_t  ctx_v[5] = {1LL << 30, 0, 3, 0, 0};
        JitCtx   ctx_r    = {1LL << 30, 0, 3};
        int rv = tieredjit_run(h, regs_v, out_v, ctx_v);
        int rr = ref_run(code, 5, regs_r, out_r, &ctx_r);
        CHECK(rv == rr && rr == JIT_DEOPT && out_v[0] == 3);
        CHECK(ctx_v[0] == ctx_r.reductions);
        tieredjit_release(h);
    }
}

static long exhaustive_starts(int tier, long programs, uint64_t seed)
{
    ref_rng = seed;
    long bad = 0;
    for (long it = 0; it < programs; it++) {
        int n = 1 + ref_rint(REF_MAX_INSTR);
        JitInstr code[REF_MAX_INSTR];
        ref_gen_program(code, n);
        int64_t words[REF_MAX_INSTR * TIEREDJIT_WORDS];
        ref_to_words(code, (size_t)n, words);
        void *h = tieredjit_compile(words, (size_t)n);
        if (!h || tieredjit_tier(h) != 1 || (tier == 2 && tieredjit_promote(h) != 2)) {
            bad++;
            tieredjit_release(h);
            continue;
        }
        for (int start = 0; start <= n; start++) {
            uint64_t init[REF_NREGS];
            for (int r = 0; r < REF_NREGS; r++) {
                init[r] = ref_rand_word();
            }
            int64_t red = 1 + ref_rint(12);
            int64_t gc  = ref_rint(4) == 0;
            uint64_t regs_v[REF_NREGS], regs_r[REF_NREGS];
            uint64_t out_v[2] = {0}, out_r[2] = {0};
            memcpy(regs_v, init, sizeof init);
            memcpy(regs_r, init, sizeof init);
            int64_t ctx_v[5] = {red, gc, start, 0, 0};
            JitCtx  ctx_r    = {red, gc, start};
            int rv = tieredjit_run(h, regs_v, out_v, ctx_v);
            int rr = ref_run(code, (size_t)n, regs_r, out_r, &ctx_r);
            if (rv != rr || out_v[0] != out_r[0] || ctx_v[0] != ctx_r.reductions ||
                memcmp(regs_v, regs_r, sizeof regs_v) != 0) {
                bad++;
            }
        }
        tieredjit_release(h);
    }
    printf("exhaustive starts, tier %d: %ld programs, %ld bad\n", tier, programs, bad);
    return bad;
}

static int prep_tier1(void *h)
{
    return tieredjit_tier(h) == 1 ? 0 : -1;
}

static int prep_tier2(void *h)
{
    return tieredjit_promote(h) == 2 ? 0 : -1;
}


#define FAKE_BOXES 256
static uint64_t fake_bits[FAKE_BOXES];
static int      fake_used;

static int fake_make(void *env, uint64_t bits, uint64_t *out)
{
    (void)env;
    if (fake_used >= FAKE_BOXES) {
        return 1;
    }
    fake_bits[fake_used] = bits;
    *out                 = ((uint64_t)fake_used << 3) | 3u;
    fake_used++;
    return 0;
}

static int fake_unbox(void *env, uint64_t word, uint64_t *bits)
{
    (void)env;
    if ((word & 7u) != 3u || (word >> 3) >= (uint64_t)fake_used) {
        return 1;
    }
    *bits = fake_bits[word >> 3];
    return 0;
}

static void install_fake_runtime(void)
{
    jitrt_install(fake_make, fake_unbox);
}

static void put(int64_t *w, int k, JitOp op, int dst, int src1, int src2, int64_t imm)
{
    int64_t *p = w + (size_t)k * TIEREDJIT_WORDS;
    memset(p, 0, TIEREDJIT_WORDS * sizeof *p);
    p[0] = (int64_t)op;
    p[1] = dst;
    p[2] = src1;
    p[3] = src2;
    p[4] = imm;
}

static uint64_t float_bits(double d)
{
    uint64_t b;
    memcpy(&b, &d, sizeof b);
    return b;
}

static double float_of(uint64_t word)
{
    uint64_t b = fake_bits[word >> 3];
    double   d;
    memcpy(&d, &b, sizeof d);
    return d;
}

static void *handle_at_tier(const int64_t *w, size_t n, int tier)
{
    void *h = tieredjit_compile(w, n);
    if (h && tier == 2) {
        CHECK(tieredjit_promote(h) == 2);
    }
    return h;
}

static int run_at(void *h, uint64_t *regs, uint64_t *out, int64_t start, int64_t *red)
{
    int64_t ctx[5] = {*red, 0, start, 0, 0};
    int     rc     = tieredjit_run(h, regs, out, ctx);
    *red           = ctx[0];
    return rc;
}

static void check_int_divmod(int64_t a, int64_t b, int tier)
{
    int64_t w[5 * TIEREDJIT_WORDS];
    put(w, 0, JOP_CONST, 0, 0, 0, a);
    put(w, 1, JOP_CONST, 1, 0, 0, b);
    put(w, 2, JOP_DIV_INT, 2, 0, 1, 0);
    put(w, 3, JOP_MOD_INT, 3, 0, 1, 0);
    put(w, 4, JOP_RET, 0, 2, 0, 0);
    void *h = handle_at_tier(w, 5, tier);
    CHECK(h != NULL);
    if (!h) {
        return;
    }
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  red             = 1LL << 30;
    CHECK(run_at(h, regs, out, 0, &red) == JIT_RETURNED);
    int64_t q = a / b;
    int64_t r = (b == -1) ? 0 : a % b;
    CHECK(regs[2] == (((uint64_t)q << 3) | 1u));
    CHECK(regs[3] == (((uint64_t)r << 3) | 1u));
    tieredjit_release(h);
}

static void check_int_divmod_deopt(int64_t a, int64_t b, JitOp op, int tier)
{
    int64_t w[3 * TIEREDJIT_WORDS];
    put(w, 0, JOP_CONST, 0, 0, 0, a);
    put(w, 1, JOP_CONST, 1, 0, 0, b);
    put(w, 2, op, 2, 0, 1, 0);
    void *h = handle_at_tier(w, 3, tier);
    CHECK(h != NULL);
    if (!h) {
        return;
    }
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  red             = 1LL << 30;
    CHECK(run_at(h, regs, out, 0, &red) == JIT_DEOPT);
    CHECK(out[0] == 2);
    CHECK(red == (1LL << 30) - 2);
    tieredjit_release(h);
}

static void check_float_arith(int tier)
{
    int64_t w[7 * TIEREDJIT_WORDS];
    put(w, 0, JOP_CONST_FLOAT, 0, 0, 0, (int64_t)float_bits(1.5));
    put(w, 1, JOP_CONST_FLOAT, 1, 0, 0, (int64_t)float_bits(0.25));
    put(w, 2, JOP_ADD_FLOAT, 2, 0, 1, 0);
    put(w, 3, JOP_SUB_FLOAT, 3, 0, 1, 0);
    put(w, 4, JOP_MUL_FLOAT, 4, 0, 1, 0);
    put(w, 5, JOP_DIV_FLOAT, 5, 0, 1, 0);
    put(w, 6, JOP_RET, 0, 5, 0, 0);
    void *h = handle_at_tier(w, 7, tier);
    CHECK(h != NULL);
    if (!h) {
        return;
    }
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  red             = 1LL << 30;
    CHECK(run_at(h, regs, out, 0, &red) == JIT_RETURNED);
    CHECK(float_of(regs[2]) == 1.75);
    CHECK(float_of(regs[3]) == 1.25);
    CHECK(float_of(regs[4]) == 0.375);
    CHECK(float_of(regs[5]) == 6.0);
    CHECK(out[0] == regs[5]);
    tieredjit_release(h);
}

static void check_float_div_zero(int tier)
{
    int64_t w[3 * TIEREDJIT_WORDS];
    put(w, 0, JOP_CONST_FLOAT, 0, 0, 0, (int64_t)float_bits(1.0));
    put(w, 1, JOP_CONST_FLOAT, 1, 0, 0, (int64_t)float_bits(0.0));
    put(w, 2, JOP_DIV_FLOAT, 2, 0, 1, 0);
    void *h = handle_at_tier(w, 3, tier);
    CHECK(h != NULL);
    if (!h) {
        return;
    }
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  red             = 1LL << 30;
    CHECK(run_at(h, regs, out, 0, &red) == JIT_DEOPT);
    CHECK(out[0] == 2);
    CHECK(red == (1LL << 30) - 2);
    tieredjit_release(h);
}

static void check_boxed_operand_deopts(int tier)
{
    int64_t w[2 * TIEREDJIT_WORDS];
    put(w, 0, JOP_DIV_INT, 2, 0, 1, 0);
    put(w, 1, JOP_RET, 0, 2, 0, 0);
    void *h = handle_at_tier(w, 2, tier);
    CHECK(h != NULL);
    if (!h) {
        return;
    }
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    regs[0] = (5ull << 3) | 3u;
    regs[1] = (2ull << 3) | 1u;
    int64_t red = 1LL << 30;
    CHECK(run_at(h, regs, out, 0, &red) == JIT_DEOPT);
    CHECK(out[0] == 0);
    CHECK(red == 1LL << 30);
    tieredjit_release(h);
}

static void check_const_bool_none(int tier)
{
    int64_t w[4 * TIEREDJIT_WORDS];
    put(w, 0, JOP_CONST_BOOL, 0, 0, 0, 1);
    put(w, 1, JOP_CONST_BOOL, 1, 0, 0, 0);
    put(w, 2, JOP_CONST_NONE, 2, 0, 0, 0);
    put(w, 3, JOP_RET, 0, 2, 0, 0);
    void *h = handle_at_tier(w, 4, tier);
    CHECK(h != NULL);
    if (!h) {
        return;
    }
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  red             = 1LL << 30;
    CHECK(run_at(h, regs, out, 0, &red) == JIT_RETURNED);
    CHECK(regs[0] == JIT_TRUE);
    CHECK(regs[1] == JIT_FALSE);
    CHECK(regs[2] == JIT_NONE_WORD);
    CHECK(out[0] == JIT_NONE_WORD);
    tieredjit_release(h);
}

static void test_runtime_ops(void)
{
    install_fake_runtime();
    for (int tier = 1; tier <= 2; tier++) {
        check_int_divmod(7, 2, tier);
        check_int_divmod(-7, 2, tier);
        check_int_divmod(7, -2, tier);
        check_int_divmod(-7, -2, tier);
        check_int_divmod(9, -1, tier);
        check_int_divmod(-9, -1, tier);
        check_int_divmod(0, 5, tier);
        check_int_divmod_deopt(5, 0, JOP_DIV_INT, tier);
        check_int_divmod_deopt(5, 0, JOP_MOD_INT, tier);
        check_int_divmod_deopt(JIT_INT_MIN, -1, JOP_DIV_INT, tier);
        check_int_divmod(JIT_INT_MIN + 1, -1, tier);
        check_int_divmod(JIT_INT_MIN, 2, tier);
        check_int_divmod(JIT_INT_MAX, 3, tier);
        check_int_divmod(JIT_INT_MIN, -3, tier);
        check_float_arith(tier);
        check_float_div_zero(tier);
        check_boxed_operand_deopts(tier);
        check_const_bool_none(tier);
    }
    jitrt_install(NULL, NULL);
    for (int tier = 1; tier <= 2; tier++) {
        int64_t w[1 * TIEREDJIT_WORDS];
        put(w, 0, JOP_CONST_FLOAT, 0, 0, 0, (int64_t)float_bits(1.0));
        void *h = handle_at_tier(w, 1, tier);
        CHECK(h != NULL);
        if (h) {
            uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
            int64_t  red             = 1LL << 30;
            CHECK(run_at(h, regs, out, 0, &red) == JIT_DEOPT);
            CHECK(out[0] == 0);
            tieredjit_release(h);
        }
    }
    install_fake_runtime();
}

int main(void)
{
    test_tier_progression();
    test_runtime_ops();
    test_resumptions_do_not_count();
    test_promote_steps_through_tiers();
    test_tier2_code_differs_from_tier1();
    test_chain_entry_still_checks_operands();

    long bad = 0;
    RefVariant t1 = {"tier1", tieredjit_compile, tieredjit_run, tieredjit_release, prep_tier1};
    RefVariant t2 = {"tier2", tieredjit_compile, tieredjit_run, tieredjit_release, prep_tier2};
    bad += ref_fuzz(&t1, 50000, 1) + ref_fuzz(&t1, 50000, 2);
    bad += ref_fuzz(&t2, 50000, 1) + ref_fuzz(&t2, 50000, 2);
    bad += exhaustive_starts(1, 3000, 5);
    bad += exhaustive_starts(2, 3000, 6);

    if (ref_failures || bad) {
        printf("tiered: FAILED (%d checks, %ld mismatches)\n", ref_failures, bad);
        return 1;
    }
    printf("tiered: OK\n");
    return 0;
}
