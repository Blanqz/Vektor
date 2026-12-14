#include "jit_alt.h"

#include <stdint.h>

static int (*g_float_step)(void *env, int64_t op, uint64_t a, uint64_t b, uint64_t *out);
static int (*g_object_step)(void *env, int64_t idx, int64_t *ctx);

typedef int (*EnterFn)(void *env, int64_t idx, int64_t *ctx, void **res);
typedef uint64_t *(*LeaveFn)(void *env, int64_t *ctx, uint64_t value);
typedef void (*ResumeFn)(void *env, int64_t pc);
static EnterFn  g_enter;
static LeaveFn  g_leave;
static ResumeFn g_resume;
typedef int (*FuncRefFn)(void *env, int64_t idx);
static FuncRefFn g_funcref;
static int      g_backend;

#define JITALT_NATIVE_DEPTH 64
static __thread int g_depth;

void jitalt_install_calls(EnterFn enter, LeaveFn leave, ResumeFn resume, FuncRefFn funcref)
{
    g_enter   = enter;
    g_leave   = leave;
    g_resume  = resume;
    g_funcref = funcref;
}

int jitalt_funcref(void *ctx, int64_t idx)
{
    if (!g_funcref) {
        return 1;
    }
    void *env = ((void *const *)ctx)[3];
    return g_funcref(env, idx);
}

void jitalt_set_backend(int backend)
{
    g_backend = backend;
}

int jitalt_call(void *ctx_v, int64_t idx, uint64_t **win)
{
    int64_t *ctx = ctx_v;
    void    *env = ((void *const *)ctx_v)[3];
    void    *res[2] = {NULL, NULL};

    if (g_depth >= JITALT_NATIVE_DEPTH || !g_enter || !g_leave || !g_resume) {
        return 1;
    }
    if (g_enter(env, idx, ctx, res) != 0) {
        return 1;
    }
    void     *handle = res[0];
    uint64_t *callee = res[1];
    int64_t   cc[4]  = {ctx[0], ctx[1], 0, (int64_t)(intptr_t)env};
    uint64_t  out[1] = {0};

    g_depth++;
    int rc = jitalt_run(g_backend, handle, callee, out, cc);
    g_depth--;
    ctx[0] = cc[0];

    if (rc == 0) {
        *win = g_leave(env, ctx, out[0]);
        return 0;
    }
    if (out[0] != UINT64_MAX) {
        g_resume(env, (int64_t)out[0]);
    }
    return 2;
}

void jitalt_install_objects(int (*step)(void *env, int64_t idx, int64_t *ctx))
{
    g_object_step = step;
}

int jitalt_object_step(void *ctx, int64_t idx)
{
    if (!g_object_step) {
        return 1;
    }
    void *env = ((void *const *)ctx)[3];
    return g_object_step(env, idx, (int64_t *)ctx);
}

void jitalt_install_float(int (*step)(void *env, int64_t op, uint64_t a, uint64_t b, uint64_t *out))
{
    g_float_step = step;
}

int jitalt_float_step(void *ctx, int64_t op, uint64_t a, uint64_t b, uint64_t *out)
{
    if (!g_float_step) {
        return 1;
    }
    void *env = ((void *const *)ctx)[3];
    return g_float_step(env, op, a, b, out);
}

void *altjit_lazy_compile(const int64_t *words, size_t count);
int   altjit_lazy_run(void *h, uint64_t *regs, uint64_t *out, int64_t *ctx);
void *altjit_method_compile(const int64_t *words, size_t count);
int   altjit_method_run(void *h, uint64_t *regs, uint64_t *out, int64_t *ctx);
void *altjit_normal_compile(const int64_t *words, size_t count);
int   altjit_normal_run(void *h, uint64_t *regs, uint64_t *out, int64_t *ctx);
void *altjit_pre_compile(const int64_t *words, size_t count);
int   altjit_pre_run(void *h, uint64_t *regs, uint64_t *out, int64_t *ctx);
void *altjit_osr_compile(const int64_t *words, size_t count);
int   altjit_osr_run(void *h, uint64_t *regs, uint64_t *out, int64_t *ctx);
void *altjit_template_compile(const int64_t *words, size_t count);
int   altjit_template_run(void *h, uint64_t *regs, uint64_t *out, int64_t *ctx);

void *jitalt_compile(int backend, const int64_t *words, size_t count)
{
    switch (backend) {
        case JITALT_TEMPLATE: return altjit_template_compile(words, count);
        case JITALT_LAZY:     return altjit_lazy_compile(words, count);
        case JITALT_METHOD:   return altjit_method_compile(words, count);
        case JITALT_NORMAL:   return altjit_normal_compile(words, count);
        case JITALT_PRE:      return altjit_pre_compile(words, count);
        case JITALT_OSR:      return altjit_osr_compile(words, count);
        default:              return NULL;
    }
}

int jitalt_run(int backend, void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    switch (backend) {
        case JITALT_TEMPLATE: return altjit_template_run(handle, regs, out, ctx);
        case JITALT_LAZY:     return altjit_lazy_run(handle, regs, out, ctx);
        case JITALT_METHOD:   return altjit_method_run(handle, regs, out, ctx);
        case JITALT_NORMAL:   return altjit_normal_run(handle, regs, out, ctx);
        case JITALT_PRE:      return altjit_pre_run(handle, regs, out, ctx);
        case JITALT_OSR:      return altjit_osr_run(handle, regs, out, ctx);
        default:              return 1;
    }
}

void jitalt_publish(void **slot, void *handle)
{
    __atomic_store_n(slot, handle, __ATOMIC_RELEASE);
}

void *jitalt_load(void **slot)
{
    return __atomic_load_n(slot, __ATOMIC_ACQUIRE);
}
