#include "jit_lazy.h"

#include "../testing/jit_ref.h"

static uint64_t run_const(void *h)
{
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  ctx[3]          = {1LL << 30, 0, 0};
    CHECK(lazyjit_run(h, regs, out, ctx) == JIT_RETURNED);
    return out[0];
}

static void test_defers_codegen_until_first_run(void)
{
    int64_t w[2 * LAZYJIT_WORDS];
    ref_const_program(w, 9);
    void *h = lazyjit_compile(w, 2);
    CHECK(h != NULL);
    CHECK(!lazyjit_is_compiled(h));
    CHECK(run_const(h) == ref_box(9));
    CHECK(lazyjit_is_compiled(h));
    lazyjit_release(h);
}

static void test_shares_handles_by_content(void)
{
    int64_t w[2 * LAZYJIT_WORDS];
    ref_const_program(w, 4);
    void *a = lazyjit_compile(w, 2);
    void *b = lazyjit_compile(w, 2);
    CHECK(a != NULL && a == b);
    lazyjit_release(a);
    CHECK(run_const(b) == ref_box(4));
    lazyjit_release(b);
}

static void test_force_generates_without_running(void)
{
    int64_t w[2 * LAZYJIT_WORDS];
    ref_const_program(w, 2);
    void *h = lazyjit_compile(w, 2);
    CHECK(lazyjit_force(h) == 0 && lazyjit_is_compiled(h));
    CHECK(run_const(h) == ref_box(2));
    lazyjit_release(h);
}

static void test_invalid_program_fails_on_first_run(void)
{
    int64_t w[2 * LAZYJIT_WORDS];
    ref_const_program(w, 1);
    w[0] = 99;
    void *h = lazyjit_compile(w, 2);
    CHECK(h != NULL);
    CHECK(!lazyjit_is_compiled(h));
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  ctx[3]          = {1LL << 30, 0, 0};
    CHECK(lazyjit_run(h, regs, out, ctx) == JIT_NOT_RUN);
    CHECK(!lazyjit_is_compiled(h));
    lazyjit_release(h);
}

int main(void)
{
    test_defers_codegen_until_first_run();
    test_shares_handles_by_content();
    test_force_generates_without_running();
    test_invalid_program_fails_on_first_run();

    RefVariant v = {"lazy", lazyjit_compile, lazyjit_run, lazyjit_release, lazyjit_force};
    long bad = ref_fuzz(&v, 50000, 1) + ref_fuzz(&v, 50000, 2);

    if (ref_failures || bad) {
        printf("lazy: FAILED (%d checks, %ld fuzz)\n", ref_failures, bad);
        return 1;
    }
    printf("lazy: OK\n");
    return 0;
}
