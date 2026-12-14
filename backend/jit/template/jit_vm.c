#include "jit_vm.h"

#include "jit_template.h"

#include <stdlib.h>

typedef struct {
    JitFunc   f;
    JitInstr *code;
} VkJit;

void *vkjit_compile(const int64_t *words, size_t count)
{
    if (count == 0) {
        return NULL;
    }
    JitInstr *code = calloc(count, sizeof *code);
    VkJit    *h    = calloc(1, sizeof *h);
    if (!code || !h) {
        free(code);
        free(h);
        return NULL;
    }

    for (size_t i = 0; i < count; i++) {
        const int64_t *w  = words + i * VKJIT_WORDS;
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

    h->code = code;
    jit_init(&h->f, code, count);
    if (jit_compile(&h->f) != 0) {
        free(code);
        free(h);
        return NULL;
    }
    return h;
}

int vkjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx)
{
    VkJit *h  = handle;
    JitCtx c  = {ctx[0], ctx[1], ctx[2]};
    int    rc = jit_run(&h->f, regs, out, &c);
    ctx[0]    = c.reductions;
    return rc;
}

void vkjit_release(void *handle)
{
    VkJit *h = handle;
    if (!h) {
        return;
    }
    jit_free(&h->f);
    free(h->code);
    free(h);
}
