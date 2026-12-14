#include "../template/jit_template.h"

#include <stdlib.h>

#define ALT_WORDS 10

int jitalt_float_step(void *ctx, int64_t op, uint64_t a, uint64_t b, uint64_t *out);
int jitalt_object_step(void *ctx, int64_t idx);
int jitalt_call(void *ctx, int64_t idx, uint64_t **win);
int jitalt_funcref(void *ctx, int64_t idx);

typedef struct {
    JitInstr *code;
    JitFunc   f;
} AltHandle;

void *altjit_template_compile(const int64_t *words, size_t count)
{
    if (count == 0) {
        return NULL;
    }
    AltHandle *h    = calloc(1, sizeof *h);
    JitInstr  *code = calloc(count, sizeof *code);
    if (!h || !code) {
        free(h);
        free(code);
        return NULL;
    }
    for (size_t i = 0; i < count; i++) {
        const int64_t *w = words + i * ALT_WORDS;
        code[i].op        = (JitOp)w[0];
        code[i].dst       = (int)w[1];
        code[i].src1      = (int)w[2];
        code[i].src2      = (int)w[3];
        code[i].imm       = w[4];
        code[i].cmp       = (JitCmp)w[5];
        code[i].target    = (int)w[6];
        code[i].has_false = (int)w[7];
        code[i].target_f  = (int)w[8];
        code[i].safepoint = (int)w[9];
    }
    jit_init(&h->f, code, count);
    h->code = code;
    if (jit_compile(&h->f) != 0) {
        free(code);
        free(h);
        return NULL;
    }
    return h;
}

int altjit_template_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    AltHandle *h = handle;
    JitCtx c = {ctx[0], ctx[1], ctx[2], (void *)(intptr_t)ctx[3], jitalt_float_step,
                    jitalt_object_step, jitalt_call, jitalt_funcref};
    int        rc = jit_run(&h->f, regs, out, &c);
    ctx[0] = c.reductions;
    return rc;
}
