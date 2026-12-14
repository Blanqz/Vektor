#include "jit_store.h"
#include "jit_tiered.h"

#include "../testing/jit_ref.h"

#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define READERS     6
#ifndef STRESS_GENERATIONS
#define STRESS_GENERATIONS 60
#endif
#define GENERATIONS STRESS_GENERATIONS
#define GEN_SLOTS   8
#define NSLOTS      (GENERATIONS * GEN_SLOTS)

static JitStoreSlot *slots[NSLOTS];
static int64_t       words[NSLOTS][2 * TIEREDJIT_WORDS];
static pthread_mutex_t gate = PTHREAD_MUTEX_INITIALIZER;
static atomic_int    ready_gen    = 0;
static atomic_int    promoted_gen = 0;
static atomic_long   wrong_results = 0;

static void *reader(void *arg)
{
    unsigned w = (unsigned)(uintptr_t)arg;
    for (int g = 0; g < GENERATIONS; g++) {
        while (atomic_load(&ready_gen) <= g) {
            sched_yield();
        }
        while (atomic_load(&promoted_gen) <= g) {
            for (int k = 0; k < GEN_SLOTS; k++) {
                int i = g * GEN_SLOTS + k;
                uint64_t regs[REF_NREGS] = {0}, out[2] = {0};
                int64_t  ctx[5] = {1LL << 30, 0, 0, 0, 0};
                int      rc     = jitstore_run(slots[i], w, regs, out, ctx);
                if (rc != JIT_RETURNED || out[0] != ref_box(i + 1)) {
                    atomic_fetch_add(&wrong_results, 1);
                }
                if (!jitstore_native_room()) {
                    atomic_fetch_add(&wrong_results, 1);
                }
                uint64_t nregs[REF_NREGS] = {0}, nout[2] = {0};
                int64_t  nctx[5] = {1LL << 30, 0, 0, 0, 0};
                rc = jitstore_run_nested(slots[i], nregs, nout, nctx);
                if (rc != JIT_RETURNED || nout[0] != ref_box(i + 1)) {
                    atomic_fetch_add(&wrong_results, 1);
                }
            }
        }
    }
    return NULL;
}

int main(int argc, char **argv)
{
    int verify = argc > 1 && strcmp(argv[1], "verify") == 0;
    jitstore_set_verify(verify);

    for (int i = 0; i < NSLOTS; i++) {
        ref_const_program(words[i], i + 1);
        slots[i] = jitstore_slot_new();
    }

    pthread_t th[READERS];
    for (unsigned w = 0; w < READERS; w++) {
        if (pthread_create(&th[w], NULL, reader, (void *)(uintptr_t)w) != 0) {
            fprintf(stderr, "jit_store: cannot start reader thread\n");
            return 1;
        }
    }

    for (int g = 0; g < GENERATIONS; g++) {
        pthread_mutex_lock(&gate);
        for (int k = 0; k < GEN_SLOTS; k++) {
            int i = g * GEN_SLOTS + k;
            jitstore_compile(slots[i], words[i], 2);
        }
        pthread_mutex_unlock(&gate);
        atomic_store(&ready_gen, g + 1);

        for (int k = 0; k < GEN_SLOTS; k++) {
            sched_yield();
            pthread_mutex_lock(&gate);
            jitstore_promote(slots[g * GEN_SLOTS + k]);
            pthread_mutex_unlock(&gate);
        }
        atomic_store(&promoted_gen, g + 1);
    }

    for (unsigned w = 0; w < READERS; w++) {
        pthread_join(th[w], NULL);
    }

    jitstore_reclaim();
    char buf[256];
    jitstore_report(buf, sizeof buf);
    printf("%s%s\n", verify ? "verify " : "", buf);

    for (int i = 0; i < NSLOTS; i++) {
        CHECK(jitstore_state(slots[i]) == JITSTORE_COMPILED);
    }
    char expect[64];
    snprintf(expect, sizeof expect, "compiles=%d promotions=%d", NSLOTS, NSLOTS);
    CHECK(strstr(buf, expect) != NULL);
    CHECK(strstr(buf, "pending=0") != NULL);
    CHECK(strstr(buf, "violations=0") != NULL);
    CHECK(atomic_load(&wrong_results) == 0);

    if (ref_failures || atomic_load(&wrong_results) != 0) {
        printf("jit_store: FAILED (%ld wrong results, %d checks)\n",
               (long)atomic_load(&wrong_results), ref_failures);
        return 1;
    }
    printf("jit_store: ok\n");
    return 0;
}
