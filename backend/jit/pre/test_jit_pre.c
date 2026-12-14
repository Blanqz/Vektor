#include "jit_pre.h"

#include "../testing/jit_ref.h"

static uint64_t run_const(void *h)
{
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  ctx[3]          = {1LL << 30, 0, 0};
    CHECK(prejit_run(h, regs, out, ctx) == JIT_RETURNED);
    return out[0];
}

static void test_core_routines_are_pinned(void)
{
    int64_t w[2 * PREJIT_WORDS];
    ref_const_program(w, 21);
    void *core = prejit_precompile(w, 2);
    CHECK(core != NULL && prejit_is_precompiled(core));

    void *again = prejit_compile(w, 2);
    CHECK(again == core);
    prejit_release(again);
    prejit_release(core);
    prejit_release(core);
    CHECK(run_const(core) == ref_box(21));

    size_t c, a;
    prejit_stats(&c, &a);
    CHECK(c >= 1);
}

static void test_on_demand_code_is_freed_on_release(void)
{
    size_t c0, a0, c1, a1;
    prejit_stats(&c0, &a0);

    int64_t w[2 * PREJIT_WORDS];
    ref_const_program(w, 33);
    void *h = prejit_compile(w, 2);
    CHECK(h != NULL && !prejit_is_precompiled(h));
    prejit_stats(&c1, &a1);
    CHECK(a1 == a0 + 1 && c1 == c0);

    CHECK(run_const(h) == ref_box(33));
    prejit_release(h);
    prejit_stats(&c1, &a1);
    CHECK(a1 == a0 && c1 == c0);
}

static void test_precompile_pins_existing_app_entry(void)
{
    int64_t w[2 * PREJIT_WORDS];
    ref_const_program(w, 44);
    void *h = prejit_compile(w, 2);
    void *p = prejit_precompile(w, 2);
    CHECK(p == h && prejit_is_precompiled(h));
    prejit_release(h);
    CHECK(run_const(p) == ref_box(44));
}

static void test_precompile_all_counts_successes(void)
{
    int64_t a[2 * PREJIT_WORDS], b[2 * PREJIT_WORDS], c[2 * PREJIT_WORDS];
    ref_const_program(a, 50);
    ref_const_program(b, 51);
    ref_const_program(c, 52);
    const int64_t *funcs[3] = {a, b, c};
    size_t         counts[3] = {2, 2, 0};
    CHECK(prejit_precompile_all(funcs, counts, 3) == 2);
}

int main(void)
{
    test_core_routines_are_pinned();
    test_on_demand_code_is_freed_on_release();
    test_precompile_pins_existing_app_entry();
    test_precompile_all_counts_successes();

    RefVariant on_demand = {"pre-app", prejit_compile, prejit_run, prejit_release, NULL};
    RefVariant core      = {"pre-core", prejit_precompile, prejit_run, prejit_release, NULL};
    long bad = ref_fuzz(&on_demand, 50000, 1) + ref_fuzz(&on_demand, 50000, 2);
    bad += ref_fuzz(&core, 3000, 3);

    if (ref_failures || bad) {
        printf("pre: FAILED (%d checks, %ld fuzz)\n", ref_failures, bad);
        return 1;
    }
    printf("pre: OK\n");
    return 0;
}
