

#ifndef VEKTOR_JIT_NORMAL_H
#define VEKTOR_JIT_NORMAL_H

#include <stddef.h>
#include <stdint.h>
#include "../tiered/jit_store.h"

#define jit_init normal_jit_init
#define jit_compile normal_jit_compile
#define jit_run normal_jit_run
#define jit_execute normal_jit_execute
#define jit_free normal_jit_free

typedef enum {
    JOP_CONST,
    JOP_MOVE,
    JOP_ADD_INT,
    JOP_SUB_INT,
    JOP_MUL_INT,
    JOP_ICMP,
    JOP_BR,

    JOP_JMP,
    JOP_LABEL,
    JOP_RET,
    JOP_SAFEPOINT,
    JOP_CONST_BOOL,
    JOP_CONST_NONE,
    JOP_DIV_INT,
    JOP_MOD_INT,
    JOP_CONST_FLOAT,
    JOP_ADD_FLOAT,
    JOP_SUB_FLOAT,
    JOP_MUL_FLOAT,
    JOP_DIV_FLOAT,
    JOP_CALL,
    JOP_FUNC_REF,
    JOP_OBJECT,
    JOP_DEOPT,
    JOP_UNSUPPORTED
} JitOp;

typedef enum { JCMP_EQ, JCMP_NE, JCMP_LT, JCMP_LE, JCMP_GT, JCMP_GE } JitCmp;

typedef struct {
    JitOp   op;
    int     dst;
    int     src1;
    int     src2;
    int64_t imm;
    JitCmp  cmp;
    int     target;
    int     has_false;
    int     target_f;
    int     safepoint;
} JitInstr;

#define JIT_TAG_INT   1u
#define JIT_TRUE      10u
#define JIT_FALSE     2u
#define JIT_INT_MIN   (-(1LL << 60))
#define JIT_INT_MAX   ((1LL << 60) - 1)

#define JIT_NOT_RUN   (-1)
#define JIT_RETURNED  0
#define JIT_DEOPT     1

#define JIT_THRESHOLD 2

typedef int (*JitFloatFn)(void *ctx, int64_t op, uint64_t a, uint64_t b, uint64_t *out);
typedef int (*JitObjectFn)(void *ctx, int64_t idx);
typedef int (*JitCallFn)(void *ctx, int64_t idx, uint64_t **win);
typedef struct {
    int64_t reductions;
    int64_t gc_pending;
    int64_t start;
    void   *env;
    JitFloatFn float_fn;
    JitObjectFn object_fn;
    JitCallFn call_fn;
    JitObjectFn funcref_fn;
} JitCtx;

typedef int (*JitEntry)(uint64_t *regs, uint64_t *out, JitCtx *ctx);

typedef enum { JIT_COLD, JIT_COMPILED, JIT_REJECTED } JitState;

typedef struct {
    const JitInstr *code;
    size_t          count;
    unsigned        calls;
    JitState        state;
    uint8_t        *mem;
    size_t          mem_size;
    JitEntry        entry;
    JitStoreSlot   *store;
} JitFunc;

void jit_init(JitFunc *f, const JitInstr *code, size_t count);

int jit_compile(JitFunc *f);

int jit_run(JitFunc *f, uint64_t *regs, uint64_t *out, JitCtx *ctx);

int jit_execute(JitFunc *f, uint64_t *regs, uint64_t *out);

void jit_free(JitFunc *f);

#define NKJIT_WORDS          10
#define NKJIT_CACHE_CAPACITY 32

void *nkjit_compile(const int64_t *words, size_t count);
int   nkjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  nkjit_release(void *handle);

void *nkjit_cache_lookup(const int64_t *words, size_t count);
void  nkjit_cache_invalidate(const int64_t *words, size_t count);
void  nkjit_cache_stats(size_t *hits, size_t *misses, size_t *evictions, size_t *size);

#endif
