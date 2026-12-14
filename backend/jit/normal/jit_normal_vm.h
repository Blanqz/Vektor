#ifndef VEKTOR_JIT_NORMAL_VM_H
#define VEKTOR_JIT_NORMAL_VM_H

#include <stddef.h>
#include <stdint.h>

#define NKJIT_WORDS 10

void *nkjit_compile(const int64_t *words, size_t count);
int   nkjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  nkjit_release(void *handle);

#endif