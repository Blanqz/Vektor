#ifndef VEKTOR_JIT_TIERED_VM_H
#define VEKTOR_JIT_TIERED_VM_H

#include <stddef.h>
#include <stdint.h>

#define TIEREDJIT_WORDS 10

void *tieredjit_compile(const int64_t *words, size_t count);
int   tieredjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  tieredjit_release(void *handle);

#endif



