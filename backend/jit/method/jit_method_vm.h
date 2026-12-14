#ifndef VEKTOR_JIT_METHOD_VM_H
#define VEKTOR_JIT_METHOD_VM_H

#include <stddef.h>
#include <stdint.h>

#define METHODJIT_WORDS 10

void *methodjit_compile(const int64_t *words, size_t count);
int   methodjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  methodjit_release(void *handle);

#endif

