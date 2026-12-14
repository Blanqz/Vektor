#include "jit_method.h"

#include "../testing/jit_ref.h"

static void test_compiles_at_call_threshold(void)
{
    methodjit_set_threshold(3);
    int64_t w[2 * METHODJIT_WORDS];
    ref_const_program(w, 6);
    void *h = methodjit_compile(w, 2);
    CHECK(h != NULL && !methodjit_is_compiled(h));

    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  ctx[3]          = {1LL << 30, 0, 0};

    CHECK(methodjit_run(h, regs, out, ctx) == JIT_NOT_RUN);
    CHECK(methodjit_run(h, regs, out, ctx) == JIT_NOT_RUN);
    CHECK(methodjit_calls(h) == 2 && !methodjit_is_compiled(h));

    CHECK(methodjit_run(h, regs, out, ctx) == JIT_RETURNED);
    CHECK(out[0] == ref_box(6));
    CHECK(methodjit_is_compiled(h));
    methodjit_release(h);
    methodjit_set_threshold(METHODJIT_CALL_THRESHOLD);
}

static void test_resumption_is_not_a_call(void)
{
    int64_t w[2 * METHODJIT_WORDS];
    ref_const_program(w, 5);
    void *h = methodjit_compile(w, 2);
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  ctx[3]          = {1LL << 30, 0, 1};
    CHECK(methodjit_run(h, regs, out, ctx) == JIT_NOT_RUN);
    CHECK(methodjit_calls(h) == 0);
    methodjit_release(h);
}

static void test_handles_are_per_slot(void)
{
    int64_t w[2 * METHODJIT_WORDS];
    ref_const_program(w, 1);
    void *a = methodjit_compile(w, 2);
    void *b = methodjit_compile(w, 2);
    CHECK(a != NULL && b != NULL && a != b);
    methodjit_release(a);
    methodjit_release(b);
}

static void test_invalid_program_is_rejected(void)
{
    int64_t w[2 * METHODJIT_WORDS];
    ref_const_program(w, 1);
    w[0] = 99;
    CHECK(methodjit_compile(w, 2) == NULL);
}

int main(void)
{
    test_compiles_at_call_threshold();
    test_resumption_is_not_a_call();
    test_handles_are_per_slot();
    test_invalid_program_is_rejected();

    RefVariant v = {"method", methodjit_compile, methodjit_run, methodjit_release, methodjit_force};
    long bad = ref_fuzz(&v, 50000, 1) + ref_fuzz(&v, 50000, 2);

    if (ref_failures || bad) {
        printf("method: FAILED (%d checks, %ld fuzz)\n", ref_failures, bad);
        return 1;
    }
    printf("method: OK\n");
    return 0;
}
