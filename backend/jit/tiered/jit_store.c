
#include "jit_store.h"
#include "jit_tiered.h"

#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct Published {
    void             *handle;
    int               tier;
    _Atomic int       reclaimed;
    struct Published *next;
} Published;

struct JitStoreSlot {
    _Atomic(Published *) cur;
    _Atomic int          state;
    _Atomic int          tier;
    _Atomic unsigned     cold_calls;
    _Atomic unsigned     calls;
    _Atomic unsigned     backedges;
    void                *owner;
};

static Published *retired            = NULL;
static unsigned long long n_compiles   = 0;
static unsigned long long n_promotions = 0;
static unsigned long long n_retired    = 0;
static unsigned long long n_reclaimed  = 0;
static int verify                    = 0;

#define CACHE_LINE 64
#define HAZ_SLOTS  (JITSTORE_NATIVE_DEPTH + 1)

typedef struct {
    _Atomic(Published *) hazard[HAZ_SLOTS];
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

JitStoreSlot *jitstore_slot_new(void)
{
    JitStoreSlot *s = calloc(1, sizeof *s);
    if (s) {
        atomic_init(&s->cur, NULL);
        atomic_init(&s->state, JITSTORE_COLD);
        atomic_init(&s->tier, 0);
        atomic_init(&s->cold_calls, 0);
        atomic_init(&s->calls, 0);
        atomic_init(&s->backedges, 0);
    }
    return s;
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
    Published *p;
    WorkerLine *wl = &worker_line[tls_worker];
    _Atomic(Published *) *hz = &wl->hazard[depth];
    do {
        p = atomic_load(&s->cur);
        if (!p) {
            return JIT_NOT_RUN;
        }
        atomic_store(hz, p);
    } while (atomic_load(&s->cur) != p);

    wl->runs++;
    if (atomic_load(&p->reclaimed)) {
        wl->violations++;
    }
    int rc = tieredjit_run(p->handle, regs, out, ctx);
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

static Published *new_entry(void *handle, int tier)
{
    Published *p = calloc(1, sizeof *p);
    if (p) {
        p->handle = handle;
        p->tier   = tier;
        atomic_init(&p->reclaimed, 0);
        p->next   = NULL;
    }
    return p;
}

void jitstore_reclaim(void)
{
    static Published *held[JITSTORE_MAX_WORKERS * HAZ_SLOTS];
    for (unsigned w = 0; w < JITSTORE_MAX_WORKERS; w++) {
        for (unsigned d = 0; d < HAZ_SLOTS; d++) {
            held[w * HAZ_SLOTS + d] = atomic_load(&worker_line[w].hazard[d]);
        }
    }

    Published **pp = &retired;
    while (*pp) {
        Published *r = *pp;
        int        in_use = 0;
        for (unsigned i = 0; i < JITSTORE_MAX_WORKERS * HAZ_SLOTS && !in_use; i++) {
            in_use = held[i] == r;
        }
        if (in_use) {
            pp = &r->next;
            continue;
        }
        *pp = r->next;
        n_reclaimed++;
        if (verify) {
            atomic_store(&r->reclaimed, 1);
            r->next = NULL;
        } else {
            tieredjit_release(r->handle);
            free(r);
        }
    }
}

static void publish(JitStoreSlot *s, Published *np)
{
    Published *old = atomic_exchange(&s->cur, np);
    atomic_store(&s->tier, np->tier);
    if (old) {
        old->next = retired;
        retired   = old;
        n_retired++;
    }
    jitstore_reclaim();
}

int jitstore_compile(JitStoreSlot *s, const int64_t *words, size_t count)
{
    int st = atomic_load(&s->state);
    if (st != JITSTORE_COLD) {
        return st == JITSTORE_COMPILED ? 0 : -1;
    }
    void *h = tieredjit_compile(words, count);
    if (!h) {
        atomic_store(&s->state, JITSTORE_REJECTED);
        return -1;
    }
    Published *np = new_entry(h, 1);
    if (!np) {
        tieredjit_release(h);
        atomic_store(&s->state, JITSTORE_REJECTED);
        return -1;
    }
    n_compiles++;
    publish(s, np);
    atomic_store(&s->state, JITSTORE_COMPILED);
    return 0;
}

void jitstore_reject(JitStoreSlot *s)
{
    if (atomic_load(&s->state) == JITSTORE_COLD) {
        atomic_store(&s->state, JITSTORE_REJECTED);
    }
}

int jitstore_promote(JitStoreSlot *s)
{
    Published *cur = atomic_load(&s->cur);
    if (!cur) {
        return 0;
    }
    if (cur->tier != 1) {
        return cur->tier;
    }
    void *h = tieredjit_promote_copy(cur->handle, 2);
    Published *np = h ? new_entry(h, 2) : NULL;
    if (h && !np) {
        tieredjit_release(h);
    }
    if (!np) {
        atomic_store(&s->calls, 0);
        return 1;
    }
    n_promotions++;
    publish(s, np);
    atomic_store(&s->calls, 0);
    return 2;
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
                     "pending=%llu violations=%llu",
                     n_compiles, n_promotions, runs, n_retired, n_reclaimed,
                     n_retired - n_reclaimed, violations);
    return n < 0 ? 0 : (size_t)n < cap ? (size_t)n : cap - 1;
}
