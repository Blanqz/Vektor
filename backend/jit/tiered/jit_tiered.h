

#ifndef VEKTOR_JIT_TIERED_H
#define VEKTOR_JIT_TIERED_H

#include <stddef.h>
#include <stdint.h>

#define jit_init tiered_jit_init
#define jit_compile tiered_jit_compile
#define jit_run tiered_jit_run
#define jit_execute tiered_jit_execute
#define jit_free tiered_jit_free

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
    JOP_SELF,
    JOP_LEN,
    JOP_TO_STRING,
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
#define JIT_NONE_WORD 0x8000000000000002ULL

#define JIT_NOT_RUN   (-1)
#define JIT_RETURNED  0
#define JIT_DEOPT     1

#define JIT_THRESHOLD 2

typedef struct {
    int64_t          reductions;
    int64_t          gc_pending;
    int64_t          start;
    void            *env;
    const JitInstr  *code;
    int64_t          self_word;
} JitCtx;


typedef struct {
    int32_t  func;
    int32_t  reg_count;
    int32_t  pc;
    int32_t  base;
    int32_t  ret_dest;
    uint8_t  has_ret;
    uint32_t owned_mask;
} JitFrame;

typedef struct {
    void    *native;
    int32_t  frame_size;
    uint32_t owned_mask;
} JitFuncInfo;

typedef struct {
    JitFrame           *frames;
    int64_t             frames_len;
    uint64_t           *stack;
    int64_t             stack_len;
    int32_t            *depth;
    int32_t            *sp;
    const int32_t      *args;
    const JitFuncInfo *calls;
    int64_t             calls_len;
    uint64_t            zero;
} JitView;

void jitrt_install(int (*make_float)(void *env, uint64_t bits, uint64_t *out),
                   int (*unbox_float)(void *env, uint64_t word, uint64_t *bits));

void jitrt_install_calls(int (*enter)(void *env, int64_t idx, int64_t *ctx, void **res),
                         uint64_t *(*leave)(void *env, int64_t *ctx, uint64_t value),
                         void (*resume)(void *env, int64_t pc),
                         int (*funcref)(void *env, int64_t idx));

void jitrt_install_objects(int (*step)(void *env, int64_t idx, int64_t *ctx));

void jitrt_install_builtin(int (*step)(void *env, int64_t op, uint64_t a, uint64_t *out));

void jitrt_install_promote(int (*promote)(void *env, void *owner));

void jitrt_install_float(int (*step)(void *env, int64_t op, uint64_t a, uint64_t b, uint64_t *out));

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
} JitFunc;

void jit_init(JitFunc *f, const JitInstr *code, size_t count);

int jit_compile(JitFunc *f);

int jit_run(JitFunc *f, uint64_t *regs, uint64_t *out, JitCtx *ctx);

int jit_execute(JitFunc *f, uint64_t *regs, uint64_t *out);

void jit_free(JitFunc *f);

#define TIEREDJIT_WORDS 10
#define TIERED_TIER2_CALLS 16

void *tieredjit_compile(const int64_t *words, size_t count);
int   tieredjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  tieredjit_release(void *handle);

void *tieredjit_cache_lookup(const int64_t *words, size_t count);

int    tieredjit_tier(void *handle);
int    tieredjit_promote(void *handle);
void *tieredjit_promote_copy(void *handle, int to_tier);
size_t tieredjit_code_bytes(void *handle);

#endif
