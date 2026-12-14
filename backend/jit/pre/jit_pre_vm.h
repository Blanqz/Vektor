#ifndef VEKTOR_JIT_PRE_VM_H
#define VEKTOR_JIT_PRE_VM_H

#include <stddef.h>
#include <stdint.h>

#define PREJIT_WORDS 10

void *prejit_compile(const int64_t *words, size_t count);
int   prejit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  prejit_release(void *handle);

#endif
