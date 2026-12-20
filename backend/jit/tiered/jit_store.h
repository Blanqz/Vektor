#ifndef VEKTOR_JIT_STORE_H
#define VEKTOR_JIT_STORE_H

#include <stddef.h>
#include <stdint.h>
#include <stdatomic.h>

#define JITSTORE_MAX_WORKERS 64

#define JITSTORE_NATIVE_DEPTH 64

#define JITSTORE_COLD     0
#define JITSTORE_COMPILED 1
#define JITSTORE_ACTIVE   2
#define JITSTORE_REJECTED 3
#define JITSTORE_RETIRED  4

#define JSV_COLD     0
#define JSV_COMPILED 1
#define JSV_ACTIVE   2
#define JSV_REJECTED 3
#define JSV_RETIRED  4

#define JITSTORE_MAX_VERSIONS_PER_FUNCTION 8
#define JITSTORE_BASELINE_VERSION_ID       0

typedef void *(*JitStoreCompileFn)(const int64_t *words, size_t count);
typedef int   (*JitStoreRunFn)(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
typedef void  (*JitStoreReleaseFn)(void *handle);

typedef struct JitStoreVersion JitStoreVersion;
typedef struct JitStoreSlot    JitStoreSlot;

struct JitStoreVersion {
    uint64_t          version_id;
    int               tier;
    uint64_t          specialization_sig;
    uint64_t          guards_mask;
    uint64_t          deps_mask;
    uint64_t          profile_provenance;
    size_t            code_size;
    uint64_t          compile_cost_ns;
    _Atomic int       lifecycle;
    void             *handle;
    struct JitStoreVersion *next;
    _Atomic int       refs;
    JitStoreRunFn     run_fn;
    JitStoreReleaseFn release_fn;
};

struct JitStoreSlot {
    _Atomic(JitStoreVersion *) cur;
    _Atomic(JitStoreVersion *) versions;
    _Atomic int          state;
    _Atomic int          tier;
    _Atomic unsigned     cold_calls;
    _Atomic unsigned     calls;
    _Atomic unsigned     backedges;
    void                *owner;
    _Atomic unsigned     n_versions;
    _Atomic unsigned     n_active;
    struct JitStoreSlot *global_next;

    JitStoreCompileFn  compile_fn;
    JitStoreRunFn      run_fn;
    JitStoreReleaseFn  release_fn;
    
    int64_t             *words;
    size_t               words_count;
    _Atomic int          words_owned; 
};

int jitstore_run_nested(JitStoreSlot *s, uint64_t *regs, uint64_t *out, int64_t *ctx);

int jitstore_native_room(void);

JitStoreSlot *jitstore_slot_new_fn(JitStoreCompileFn compile_fn,
                                   JitStoreRunFn     run_fn,
                                   JitStoreReleaseFn release_fn);

JitStoreSlot *jitstore_slot_new(void);

void jitstore_slot_free(JitStoreSlot *s);

int jitstore_count_backedge(JitStoreSlot *s, unsigned threshold);
void jitstore_set_owner(JitStoreSlot *s, void *owner);
void *jitstore_owner(const JitStoreSlot *s);

int jitstore_count_cold(JitStoreSlot *s, unsigned threshold);

int jitstore_count_call(JitStoreSlot *s, int64_t start);

int jitstore_state(const JitStoreSlot *s);

int jitstore_run(JitStoreSlot *s, unsigned worker, uint64_t *regs, uint64_t *out, int64_t *ctx);

int jitstore_add_version(JitStoreSlot *s, void *handle, int tier,
                         uint64_t specialization_sig, uint64_t guards_mask,
                         uint64_t deps_mask, uint64_t profile_provenance,
                         size_t code_size, uint64_t compile_cost_ns,
                         int is_baseline);

int jitstore_activate_version(JitStoreSlot *s, uint64_t version_id);

JitStoreVersion *jitstore_get_version(JitStoreSlot *s, uint64_t version_id);

int jitstore_retire_version(JitStoreSlot *s, uint64_t version_id);

unsigned jitstore_version_count(const JitStoreSlot *s);

JitStoreVersion *jitstore_baseline_version(const JitStoreSlot *s);

int jitstore_evict_if_needed(JitStoreSlot *s);

int jitstore_compile(JitStoreSlot *s, const int64_t *words, size_t count);

void jitstore_reject(JitStoreSlot *s);

int jitstore_promote(JitStoreSlot *s);

void jitstore_reclaim(void);

void jitstore_set_verify(int on);

size_t jitstore_report(char *buf, size_t cap);

#endif
