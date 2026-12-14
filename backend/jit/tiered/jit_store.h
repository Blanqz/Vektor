#ifndef VEKTOR_JIT_STORE_H
#define VEKTOR_JIT_STORE_H


#include <stddef.h>
#include <stdint.h>

#define JITSTORE_MAX_WORKERS 64

#define JITSTORE_NATIVE_DEPTH 64

#define JITSTORE_COLD     0
#define JITSTORE_COMPILED 1
#define JITSTORE_REJECTED 2

typedef struct JitStoreSlot JitStoreSlot;

int jitstore_run_nested(JitStoreSlot *s, uint64_t *regs, uint64_t *out, int64_t *ctx);

int jitstore_native_room(void);

JitStoreSlot *jitstore_slot_new(void);
int jitstore_count_backedge(JitStoreSlot *s, unsigned threshold);
void jitstore_set_owner(JitStoreSlot *s, void *owner);
void *jitstore_owner(const JitStoreSlot *s);

int jitstore_count_cold(JitStoreSlot *s, unsigned threshold);

int jitstore_count_call(JitStoreSlot *s, int64_t start);

int jitstore_state(const JitStoreSlot *s);

int jitstore_run(JitStoreSlot *s, unsigned worker, uint64_t *regs, uint64_t *out, int64_t *ctx);

int jitstore_compile(JitStoreSlot *s, const int64_t *words, size_t count);

void jitstore_reject(JitStoreSlot *s);

int jitstore_promote(JitStoreSlot *s);

void jitstore_reclaim(void);

void jitstore_set_verify(int on);

size_t jitstore_report(char *buf, size_t cap);

#endif
