#include "jit_osr.h"

#include "../testing/jit_ref.h"

static int run_handle(void *h, uint64_t *regs, uint64_t *out, int64_t red, int64_t start)
{
    int64_t ctx[3] = {red, 0, start};
    int     rc     = osrjit_run(h, regs, out, ctx);
    return rc;
}

static void test_tier_progression(void)
{
    int64_t w[2 * OSRJIT_WORDS];
    ref_const_program(w, 9);
    void *h = osrjit_compile(w, 2);
    CHECK(h != NULL && osrjit_tier(h) == 1);

    for (unsigned call = 1; call <= osr_TIER2_CALLS; call++) {
        uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
        int      rc = run_handle(h, regs, out, 1LL << 30, 0);
        CHECK(rc == JIT_RETURNED);
        CHECK(out[0] == ref_box(9));
        CHECK(osrjit_tier(h) == (call < osr_TIER2_CALLS ? 1 : 2));
    }
    osrjit_release(h);
}

static void test_resumptions_do_not_count(void)
{
    int64_t w[2 * OSRJIT_WORDS];
    ref_const_program(w, 3);
    void *h = osrjit_compile(w, 2);
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    for (int i = 0; i < 2 * osr_TIER2_CALLS; i++) {
        CHECK(run_handle(h, regs, out, 1LL << 30, 1) == JIT_RETURNED);
    }
    CHECK(osrjit_tier(h) == 1);
    osrjit_release(h);
}

static void test_promote_steps_through_tiers(void)
{
    int64_t w[2 * OSRJIT_WORDS];
    ref_const_program(w, 8);
    void *h = osrjit_compile(w, 2);
    CHECK(osrjit_tier(h) == 1);
    CHECK(osrjit_promote(h) == 2);
    CHECK(osrjit_promote(h) == 2);

    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    CHECK(run_handle(h, regs, out, 1LL << 30, 0) == JIT_RETURNED && out[0] == ref_box(8));
    osrjit_release(h);
}

static void test_tier2_code_differs_from_tier1(void)
{
    int64_t w[11 * OSRJIT_WORDS];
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

    void *h = osrjit_compile(w, 11);
    size_t bytes1 = osrjit_code_bytes(h);
    osrjit_promote(h);
    size_t bytes2 = osrjit_code_bytes(h);
    printf("osr code size, 11-instruction arithmetic chain: tier 1 %zu bytes, tier 2 %zu bytes\n",
           bytes1, bytes2);
    CHECK(bytes1 > 0 && bytes2 > 0 && bytes1 != bytes2);
    osrjit_release(h);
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
    int64_t w[5 * OSRJIT_WORDS];
    ref_to_words(code, 5, w);

    for (int tier = 1; tier <= 2; tier++) {
        void *h = osrjit_compile(w, 5);
        CHECK(osrjit_tier(h) == 1);
        if (tier == 2) {
            CHECK(osrjit_promote(h) == 2);
        }
        uint64_t regs_v[REF_NREGS] = {0}, out_v[2] = {0};
        regs_v[2] = JIT_TRUE;
        uint64_t regs_r[REF_NREGS] = {0}, out_r[2] = {0};
        regs_r[2] = JIT_TRUE;
        int64_t  ctx_v[3] = {1LL << 30, 0, 3};
        JitCtx   ctx_r    = {1LL << 30, 0, 3};
        int rv = osrjit_run(h, regs_v, out_v, ctx_v);
        int rr = ref_run(code, 5, regs_r, out_r, &ctx_r);
        CHECK(rv == rr && rr == JIT_DEOPT && out_v[0] == 3);
        CHECK(ctx_v[0] == ctx_r.reductions);
        osrjit_release(h);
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
        int64_t words[REF_MAX_INSTR * OSRJIT_WORDS];
        ref_to_words(code, (size_t)n, words);
        void *h = osrjit_compile(words, (size_t)n);
        if (!h || osrjit_tier(h) != 1 || (tier == 2 && osrjit_promote(h) != 2)) {
            bad++;
            osrjit_release(h);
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
            int64_t ctx_v[3] = {red, gc, start};
            JitCtx  ctx_r    = {red, gc, start};
            int rv = osrjit_run(h, regs_v, out_v, ctx_v);
            int rr = ref_run(code, (size_t)n, regs_r, out_r, &ctx_r);
            if (rv != rr || out_v[0] != out_r[0] || ctx_v[0] != ctx_r.reductions ||
                memcmp(regs_v, regs_r, sizeof regs_v) != 0) {
                bad++;
            }
        }
        osrjit_release(h);
    }
    printf("exhaustive starts, tier %d: %ld programs, %ld bad\n", tier, programs, bad);
    return bad;
}

static int prep_tier1(void *h)
{
    return osrjit_tier(h) == 1 ? 0 : -1;
}

static int prep_tier2(void *h)
{
    return osrjit_promote(h) == 2 ? 0 : -1;
}

int main(void)
{
    test_tier_progression();
    test_resumptions_do_not_count();
    test_promote_steps_through_tiers();
    test_tier2_code_differs_from_tier1();
    test_chain_entry_still_checks_operands();

    long bad = 0;
    RefVariant t1 = {"tier1", osrjit_compile, osrjit_run, osrjit_release, prep_tier1};
    RefVariant t2 = {"tier2", osrjit_compile, osrjit_run, osrjit_release, prep_tier2};
    bad += ref_fuzz(&t1, 50000, 1) + ref_fuzz(&t1, 50000, 2);
    bad += ref_fuzz(&t2, 50000, 1) + ref_fuzz(&t2, 50000, 2);
    bad += exhaustive_starts(1, 3000, 5);
    bad += exhaustive_starts(2, 3000, 6);

    if (ref_failures || bad) {
        printf("osr: FAILED (%d checks, %ld mismatches)\n", ref_failures, bad);
        return 1;
    }
    printf("osr: OK\n");
    return 0;
}


