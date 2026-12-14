/* Multi-threaded stress for a backend's shared cache (roadmap 5.6). Included by a driver that
   defines LC_NAME, LC_WORDS, LC_COMPILE, LC_RUN and LC_RELEASE, and includes the backend header
   and jit_ref.h first. Each thread compiles, runs and releases programs drawn from a small set,
   so handles are shared, created and freed concurrently. Every run must return the program's
   value. Without the cache lock this races on the list and the refcounts. */
#include <pthread.h>

#define LC_THREADS 8
#define LC_ITERS   4000
#define LC_KINDS   7

static void *lc_worker(void *arg)
{
    unsigned seed = (unsigned)(uintptr_t)arg;
    for (int i = 0; i < LC_ITERS; i++) {
        seed = seed * 1103515245u + 12345u;
        int kind = (int)((seed >> 16) % LC_KINDS);
        int64_t w[2 * LC_WORDS];
        ref_const_program(w, kind);
        void *h = LC_COMPILE(w, 2);
        if (!h) {
            ref_failures++;
            continue;
        }
        uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
        int64_t  ctx[3]          = {1LL << 30, 0, 0};
        if (LC_RUN(h, regs, out, ctx) != JIT_RETURNED || out[0] != ref_box(kind)) {
            __sync_fetch_and_add(&ref_failures, 1);
        }
        LC_RELEASE(h);
    }
    return NULL;
}

int main(void)
{
    pthread_t th[LC_THREADS];
    for (int i = 0; i < LC_THREADS; i++) {
        pthread_create(&th[i], NULL, lc_worker, (void *)(uintptr_t)(i * 2654435761u + 1));
    }
    for (int i = 0; i < LC_THREADS; i++) {
        pthread_join(th[i], NULL);
    }
    if (ref_failures != 0) {
        printf("%s cache threads: FAIL (%d)\n", LC_NAME, ref_failures);
        return 1;
    }
    printf("%s cache threads: OK (%d threads x %d)\n", LC_NAME, LC_THREADS, LC_ITERS);
    return 0;
}
