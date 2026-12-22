
#include "jit_store.h"
#include "jit_tiered.h"

#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned long long n_compiles   = 0;
static unsigned long long n_promotions = 0;
static unsigned long long n_retired    = 0;
static unsigned long long n_reclaimed  = 0;
static unsigned long long n_versions_created = 0;
static unsigned long long n_versions_retired = 0;
static int verify                    = 0;

static _Atomic(JitStoreSlot *) global_slots = NULL;

#define CACHE_LINE 64
#define HAZ_SLOTS  (JITSTORE_NATIVE_DEPTH + 1)

typedef struct {
    _Atomic(void *) hazard[HAZ_SLOTS];
    unsigned long long   runs;
    unsigned long long   violations;
    char pad[(CACHE_LINE - (HAZ_SLOTS * sizeof(void *) + 2 * sizeof(unsigned long long)) % CACHE_LINE) % CACHE_LINE];
} WorkerLine;

static _Alignas(CACHE_LINE) WorkerLine worker_line[JITSTORE_MAX_WORKERS];

static _Thread_local unsigned tls_worker = 0;
static _Thread_local unsigned tls_depth  = 0;

#define TIER2_CALLS TIERED_TIER2_CALLS

void jitstore_set_owner(JitStoreSlot *s, void *owner)
{
    s->owner = owner;
}

void *jitstore_owner(const JitStoreSlot *s)
{
    return s->owner;
}


JitStoreSlot *jitstore_slot_new_fn(JitStoreCompileFn compile_fn,
                                   JitStoreRunFn     run_fn,
                                   JitStoreReleaseFn release_fn)
{
    JitStoreSlot *s = calloc(1, sizeof *s);
    if (!s) {
        return NULL;
    }

    atomic_init(&s->cur, NULL);
    atomic_init(&s->versions, NULL);
    atomic_init(&s->state, JITSTORE_COLD);
    atomic_init(&s->tier, 0);
    atomic_init(&s->cold_calls, 0);
    atomic_init(&s->calls, 0);
    atomic_init(&s->backedges, 0);
    s->owner = NULL;
    atomic_init(&s->n_versions, 0);
    atomic_init(&s->n_active, 0);
    atomic_init(&s->global_next, NULL);

    s->compile_fn = compile_fn;
    s->run_fn     = run_fn;
    s->release_fn = release_fn;
    s->words      = NULL;
    s->words_count = 0;
    atomic_init(&s->words_owned, 0);

    JitStoreVersion *base = calloc(1, sizeof *base);
    if (base) {
        base->version_id          = JITSTORE_BASELINE_VERSION_ID;
        base->tier                = 1;
        base->specialization_sig  = 0;
        base->guards_mask         = 0;
        base->deps_mask           = 0;
        base->profile_provenance  = 0;
        base->code_size           = 0;
        base->compile_cost_ns     = 0;
        atomic_init(&base->lifecycle, JSV_ACTIVE);
        base->handle              = NULL;
        base->next                = NULL;
        base->run_fn              = run_fn;
        base->release_fn          = release_fn;
        atomic_init(&base->refs, 0);

        atomic_store(&s->versions, base);
        atomic_store(&s->cur, base);
        atomic_store(&s->state, JITSTORE_COLD);
        atomic_store(&s->tier, 1);
        atomic_store(&s->n_versions, 1);
        atomic_store(&s->n_active, 1);
    }

    JitStoreSlot *head = atomic_load(&global_slots);
    s->global_next = head;
    while (!atomic_compare_exchange_weak(&global_slots, &head, s)) {
        s->global_next = head;
    }

    return s;
}

JitStoreSlot *jitstore_slot_new(void)
{
    return jitstore_slot_new_fn(
        (JitStoreCompileFn) tieredjit_compile,
        (JitStoreRunFn)     tieredjit_run,
        (JitStoreReleaseFn) tieredjit_release);
}

void jitstore_slot_free(JitStoreSlot *s)
{
    if (!s) return;
    JitStoreVersion *v = atomic_load(&s->versions);
    while (v) {
        JitStoreVersion *next = v->next;
        if (v->version_id != JITSTORE_BASELINE_VERSION_ID &&
            atomic_load(&v->lifecycle) != JSV_RETIRED) {
            atomic_store(&v->lifecycle, JSV_RETIRED);
            if (v->handle && v->release_fn) {
                v->release_fn(v->handle);
            }
            n_versions_retired++;
        }
        v = next;
    }
    JitStoreSlot *prev = NULL;
    JitStoreSlot *cur = atomic_load(&global_slots);
    while (cur) {
        if (cur == s) {
            if (prev) {
                prev->global_next = s->global_next;
            } else {
                atomic_store(&global_slots, s->global_next);
            }
            break;
        }
        prev = cur;
        cur = cur->global_next;
    }
    if (s->words && atomic_load(&s->words_owned)) {
        free(s->words);
    }
    free(s);
}

int jitstore_count_cold(JitStoreSlot *s, unsigned threshold)
{
    if (threshold == 0 || atomic_load(&s->state) != JITSTORE_COLD) {
        return 0;
    }
    unsigned n = atomic_load(&s->cold_calls);
    do {
        if (n >= threshold) {
            return 0;
        }
    } while (!atomic_compare_exchange_weak(&s->cold_calls, &n, n + 1));
    return n + 1 == threshold;
}

int jitstore_count_backedge(JitStoreSlot *s, unsigned threshold)
{
    if (threshold == 0 || atomic_load(&s->state) != JITSTORE_COLD) {
        return 0;
    }
    unsigned n = atomic_load(&s->backedges);
    do {
        if (n >= threshold) {
            return 0;
        }
    } while (!atomic_compare_exchange_weak(&s->backedges, &n, n + 1));
    return n + 1 == threshold;
}

int jitstore_count_call(JitStoreSlot *s, int64_t start)
{
    if (start != 0 || atomic_load(&s->tier) != 1) {
        return 0;
    }
    unsigned n = atomic_load(&s->calls);
    do {
        if (n >= TIER2_CALLS) {
            return 0;
        }
    } while (!atomic_compare_exchange_weak(&s->calls, &n, n + 1));
    return n + 1 == TIER2_CALLS;
}

int jitstore_state(const JitStoreSlot *s)
{
    return atomic_load(&s->state);
}

static int run_at(JitStoreSlot *s, unsigned depth, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    WorkerLine *wl = &worker_line[tls_worker];
    _Atomic(void *) *hz = &wl->hazard[depth];

    JitStoreVersion *v = atomic_load(&s->cur);
    if (!v) {
        return JIT_NOT_RUN;
    }

    atomic_store(hz, v);

    JitStoreVersion *v2 = atomic_load(&s->cur);
    if (v2 != v) {
        atomic_store(hz, NULL);
        return run_at(s, depth, regs, out, ctx);
    }

    wl->runs++;
    int rc = v->run_fn(v->handle, regs, out, ctx);
    atomic_store_explicit(hz, NULL, memory_order_release);
    return rc;
}

int jitstore_run(JitStoreSlot *s, unsigned worker, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    tls_worker = worker;
    tls_depth  = 0;
    return run_at(s, 0, regs, out, ctx);
}

int jitstore_native_room(void)
{
    return tls_depth < JITSTORE_NATIVE_DEPTH;
}

int jitstore_run_nested(JitStoreSlot *s, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    tls_depth++;
    int rc = run_at(s, tls_depth, regs, out, ctx);
    tls_depth--;
    return rc;
}

static JitStoreVersion *new_version(void *handle, int tier,
                                    uint64_t specialization_sig,
                                    uint64_t guards_mask,
                                    uint64_t deps_mask,
                                    uint64_t profile_provenance,
                                    size_t code_size,
                                    uint64_t compile_cost_ns,
                                    int is_baseline,
                                    JitStoreRunFn run_fn,
                                    JitStoreReleaseFn release_fn)
{
    JitStoreVersion *v = calloc(1, sizeof *v);
    if (!v) {
        return NULL;
    }
    v->version_id           = (uint64_t)atomic_fetch_add(&n_versions_created, 1) + 1;
    v->tier                 = tier;
    v->specialization_sig   = specialization_sig;
    v->guards_mask          = guards_mask;
    v->deps_mask            = deps_mask;
    v->profile_provenance   = profile_provenance;
    v->code_size            = code_size;
    v->compile_cost_ns      = compile_cost_ns;
    atomic_init(&v->lifecycle, is_baseline ? JSV_ACTIVE : JSV_COMPILED);
    v->handle               = handle;
    v->next                 = NULL;
    v->run_fn               = run_fn;
    v->release_fn           = release_fn;
    atomic_init(&v->refs, 0);
    return v;
}

static void version_list_append(JitStoreSlot *s, JitStoreVersion *v)
{
    JitStoreVersion *head = atomic_load(&s->versions);
    v->next = head;
    while (!atomic_compare_exchange_weak(&s->versions, &head, v)) {
        v->next = head;
    }
}

static JitStoreVersion *version_list_find(JitStoreSlot *s, uint64_t version_id)
{
    JitStoreVersion *v = atomic_load(&s->versions);
    while (v) {
        if (v->version_id == version_id) {
            return v;
        }
        v = v->next;
    }
    return NULL;
}

int jitstore_add_version(JitStoreSlot *s, void *handle, int tier,
                         uint64_t specialization_sig, uint64_t guards_mask,
                         uint64_t deps_mask, uint64_t profile_provenance,
                         size_t code_size, uint64_t compile_cost_ns,
                         int is_baseline)
{
    if (!s || !handle) {
        return -1;
    }

    JitStoreVersion *v = new_version(handle, tier, specialization_sig,
                                     guards_mask, deps_mask, profile_provenance,
                                     code_size, compile_cost_ns, is_baseline,
                                     s->run_fn, s->release_fn);
    if (!v) {
        return -1;
    }

    /* a version is published as current when it's the baseline, or when the slot still holds
       only its placeholder baseline. */
    JitStoreVersion *cur = atomic_load(&s->cur);
    int publish = is_baseline ||
                  (cur && cur->version_id == JITSTORE_BASELINE_VERSION_ID && cur->handle == NULL);
    if (publish) {
        if (cur && cur->version_id == JITSTORE_BASELINE_VERSION_ID) {
            atomic_store(&cur->lifecycle, JSV_RETIRED);
        }
        atomic_store(&v->lifecycle, JSV_ACTIVE);
        atomic_store(&s->cur, v);
        atomic_store(&s->state, JITSTORE_COMPILED);
        atomic_store(&s->tier, tier);
    }

    version_list_append(s, v);
    atomic_fetch_add(&s->n_versions, 1);
    if (tier == 1) {
        n_compiles++;
    }

    jitstore_evict_if_needed(s);
    return 0;
}

int jitstore_activate_version(JitStoreSlot *s, uint64_t version_id)
{
    JitStoreVersion *v = version_list_find(s, version_id);
    if (!v) {
        return -1;
    }
    int lc = atomic_load(&v->lifecycle);
    if (lc != JSV_COMPILED && lc != JSV_ACTIVE) {
        return -1;
    }
    atomic_store(&s->cur, v);
    atomic_store(&v->lifecycle, JSV_ACTIVE);
    atomic_store(&s->state, JITSTORE_ACTIVE);
    atomic_store(&s->tier, v->tier);
    atomic_fetch_add(&s->n_active, 1);
    return 0;
}

JitStoreVersion *jitstore_get_version(JitStoreSlot *s, uint64_t version_id)
{
    return version_list_find(s, version_id);
}

int jitstore_retire_version(JitStoreSlot *s, uint64_t version_id)
{
    if (version_id == JITSTORE_BASELINE_VERSION_ID) {
        return -1;  
    }
    JitStoreVersion *v = version_list_find(s, version_id);
    if (!v) {
        return -1;
    }
    if (atomic_load(&v->lifecycle) == JSV_RETIRED) {
        return 0;
    }
    atomic_store(&v->lifecycle, JSV_RETIRED);

    JitStoreVersion *cur = atomic_load(&s->cur);
    if (cur && cur->version_id == version_id) {
        JitStoreVersion *base = version_list_find(s, JITSTORE_BASELINE_VERSION_ID);
        if (base) {
            atomic_store(&s->cur, base);
            atomic_store(&s->state, JITSTORE_COMPILED);
            atomic_store(&s->tier, base->tier);
        }
    }

    n_versions_retired++;
    jitstore_reclaim();
    return 0;
}

unsigned jitstore_version_count(const JitStoreSlot *s)
{
    return atomic_load(&s->n_versions);
}

JitStoreVersion *jitstore_baseline_version(const JitStoreSlot *s)
{
    return version_list_find((JitStoreSlot *)s, JITSTORE_BASELINE_VERSION_ID);
}

int jitstore_evict_if_needed(JitStoreSlot *s)
{
    unsigned count = atomic_load(&s->n_versions);
    if (count <= JITSTORE_MAX_VERSIONS_PER_FUNCTION) {
        return 0;
    }

    JitStoreVersion *v = atomic_load(&s->versions);
    JitStoreVersion *candidate = NULL;
    while (v) {
        if (v->version_id != JITSTORE_BASELINE_VERSION_ID &&
            atomic_load(&v->lifecycle) != JSV_ACTIVE &&
            atomic_load(&v->lifecycle) != JSV_RETIRED) {
            candidate = v;
            break;
        }
        v = v->next;
    }

    if (candidate) {
        jitstore_retire_version(s, candidate->version_id);
    }
    return 0;
}

int jitstore_compile(JitStoreSlot *s, const int64_t *words, size_t count)
{
    if (!s || !s->compile_fn) {
        return -1;
    }

    void *h = s->compile_fn(words, count);
    if (!h) {
        return -1;
    }

    if (s->words && atomic_load(&s->words_owned)) {
        free(s->words);
    }
    s->words = malloc(count * sizeof(int64_t));
    if (s->words) {
        memcpy(s->words, words, count * sizeof(int64_t));
        s->words_count = count;
        atomic_store(&s->words_owned, 1);
    }

    int tier = 1;
    int rc = jitstore_add_version(s, h, tier, 0, 0, 0, 0, 0, 0, 0);
    if (rc != 0) {
        if (s->release_fn) {
            s->release_fn(h);
        }
        return -1;
    }
    return 0;
}

void jitstore_reject(JitStoreSlot *s)
{
    if (!s) return;
    JitStoreVersion *cur = atomic_load(&s->cur);
    if (cur && cur->version_id != JITSTORE_BASELINE_VERSION_ID &&
        atomic_load(&cur->lifecycle) != JSV_RETIRED) {
        atomic_store(&cur->lifecycle, JSV_REJECTED);
        JitStoreVersion *base = version_list_find(s, JITSTORE_BASELINE_VERSION_ID);
        if (base) {
            atomic_store(&s->cur, base);
            atomic_store(&s->state, JITSTORE_COMPILED);
            atomic_store(&s->tier, base->tier);
        }
    }
}

int jitstore_promote(JitStoreSlot *s)
{
    if (!s || !s->compile_fn) return 0;
    JitStoreVersion *cur = atomic_load(&s->cur);
    if (!cur) {
        return 0;
    }
    if (cur->tier != 1) {
        return cur->tier;
    }
    if (!s->words || s->words_count == 0) {
        return cur->tier;
    }
    void *h = s->compile_fn(s->words, s->words_count);
    if (!h) {
        return cur->tier;
    }
    int rc = jitstore_add_version(s, h, 2, cur->specialization_sig,
                                  cur->guards_mask, cur->deps_mask,
                                  cur->profile_provenance, 0, 0, 0);
    if (rc != 0) {
        if (s->release_fn) {
            s->release_fn(h);
        }
        return cur->tier;
    }
    n_promotions++;
    return 2;
}

void jitstore_reclaim(void)
{
    void *held[JITSTORE_MAX_WORKERS * HAZ_SLOTS];
    for (unsigned w = 0; w < JITSTORE_MAX_WORKERS; w++) {
        for (unsigned d = 0; d < HAZ_SLOTS; d++) {
            held[w * HAZ_SLOTS + d] = atomic_load(&worker_line[w].hazard[d]);
        }
    }

    JitStoreSlot *s = atomic_load(&global_slots);
    while (s) {
        JitStoreVersion *v = atomic_load(&s->versions);
        JitStoreVersion *prev = NULL;
        while (v) {
            JitStoreVersion *next = v->next;
            int protected = 0;
            for (unsigned i = 0; i < JITSTORE_MAX_WORKERS * HAZ_SLOTS; i++) {
                if (held[i] == v) {
                    protected = 1;
                    break;
                }
            }
            if (atomic_load(&v->lifecycle) == JSV_RETIRED &&
                v->version_id != JITSTORE_BASELINE_VERSION_ID &&
                !protected) {
                if (v->handle && v->release_fn) {
                    v->release_fn(v->handle);
                }
                free(v);
                n_reclaimed++;
                atomic_fetch_sub(&s->n_versions, 1);
                if (prev) {
                    prev->next = next;
                } else {
                    atomic_store(&s->versions, next);
                }
            } else {
                prev = v;
            }
            v = next;
        }
        s = s->global_next;
    }
    (void)verify;
}

void jitstore_set_verify(int on)
{
    verify = on ? 1 : 0;
}

size_t jitstore_report(char *buf, size_t cap)
{
    unsigned long long runs = 0, violations = 0;
    for (unsigned w = 0; w < JITSTORE_MAX_WORKERS; w++) {
        runs       += worker_line[w].runs;
        violations += worker_line[w].violations;
    }
    int n = snprintf(buf, cap,
                     "jit compiles=%llu promotions=%llu runs=%llu retired=%llu reclaimed=%llu "
                     "versions_created=%llu versions_retired=%llu "
                     "pending=%llu violations=%llu",
                     n_compiles, n_promotions, runs, n_retired, n_reclaimed,
                     n_versions_created, n_versions_retired,
                     n_retired - n_reclaimed, violations);
    return n < 0 ? 0 : (size_t)n < cap ? (size_t)n : cap - 1;
}
