#include "jit_normal.h"

#include "../testing/jit_ref.h"

static uint64_t run_const(void *h)
{
    uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
    int64_t  ctx[3]          = {1LL << 30, 0, 0};
    CHECK(nkjit_run(h, regs, out, ctx) == JIT_RETURNED);
    return out[0];
}

static void compile_const(int64_t k, void **h)
{
    int64_t w[2 * NKJIT_WORDS];
    ref_const_program(w, k);
    *h = nkjit_compile(w, 2);
    CHECK(*h != NULL);
}

static void test_reuse(void)
{
    int64_t w[2 * NKJIT_WORDS];
    ref_const_program(w, 11);
    void *a = nkjit_compile(w, 2);
    void *b = nkjit_compile(w, 2);
    CHECK(a != NULL && a == b);
    CHECK(run_const(a) == ref_box(11));
    nkjit_release(a);
    nkjit_release(b);
}

static void test_lru_eviction_order(void)
{
    void *h;
    size_t hits, misses, ev0, ev1, size;
    for (int64_t k = 0; k < NKJIT_CACHE_CAPACITY; k++) {
        compile_const(k, &h);
        nkjit_release(h);
    }
    nkjit_cache_stats(&hits, &misses, &ev0, &size);
    CHECK(size == NKJIT_CACHE_CAPACITY);

    compile_const(0, &h);
    nkjit_release(h);

    compile_const(NKJIT_CACHE_CAPACITY, &h);
    nkjit_release(h);

    nkjit_cache_stats(&hits, &misses, &ev1, &size);
    CHECK(ev1 - ev0 == 1 && size == NKJIT_CACHE_CAPACITY);

    int64_t w[2 * NKJIT_WORDS];
    ref_const_program(w, 1);
    CHECK(nkjit_cache_lookup(w, 2) == NULL);
    ref_const_program(w, 0);
    h = nkjit_cache_lookup(w, 2);
    CHECK(h != NULL);
    nkjit_release(h);
}

static void test_held_entry_is_never_evicted(void)
{
    void *pinned;
    void *h;
    compile_const(0, &pinned);
    for (int64_t k = 1; k < 3 * NKJIT_CACHE_CAPACITY; k++) {
        compile_const(k, &h);
        nkjit_release(h);
    }
    int64_t w[2 * NKJIT_WORDS];
    ref_const_program(w, 0);
    void *again = nkjit_cache_lookup(w, 2);
    CHECK(again == pinned);
    nkjit_release(again);
    CHECK(run_const(pinned) == ref_box(0));
    nkjit_release(pinned);
}

static void test_full_of_held_entries_returns_uncached(void)
{
    void *held[NKJIT_CACHE_CAPACITY];
    for (int64_t k = 0; k < NKJIT_CACHE_CAPACITY; k++) {
        compile_const(100 + k, &held[k]);
    }
    size_t hits, misses, ev0, ev1, size;
    nkjit_cache_stats(&hits, &misses, &ev0, &size);
    CHECK(size == NKJIT_CACHE_CAPACITY);

    void *extra;
    compile_const(500, &extra);
    nkjit_cache_stats(&hits, &misses, &ev1, &size);
    CHECK(ev1 == ev0 && size == NKJIT_CACHE_CAPACITY);
    CHECK(run_const(extra) == ref_box(500));
    nkjit_release(extra);

    for (int k = 0; k < NKJIT_CACHE_CAPACITY; k++) {
        CHECK(run_const(held[k]) == ref_box(100 + k));
        nkjit_release(held[k]);
    }
}

static void test_invalidate_while_held(void)
{
    void *h;
    compile_const(7, &h);
    int64_t w[2 * NKJIT_WORDS];
    ref_const_program(w, 7);
    nkjit_cache_invalidate(w, 2);
    CHECK(nkjit_cache_lookup(w, 2) == NULL);
    CHECK(run_const(h) == ref_box(7));
    nkjit_release(h);
}

int main(void)
{
    test_reuse();
    test_lru_eviction_order();
    test_held_entry_is_never_evicted();
    test_full_of_held_entries_returns_uncached();
    test_invalidate_while_held();

    RefVariant v = {"normal", nkjit_compile, nkjit_run, nkjit_release, NULL};
    long bad = ref_fuzz(&v, 50000, 1) + ref_fuzz(&v, 50000, 2);

    if (ref_failures || bad) {
        printf("normal: FAILED (%d checks, %ld fuzz)\n", ref_failures, bad);
        return 1;
    }
    printf("normal: OK\n");
    return 0;
}
