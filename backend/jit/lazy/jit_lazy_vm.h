#ifndef VEKTOR_JIT_LAZY_VM_H
#define VEKTOR_JIT_LAZY_VM_H

#include <stddef.h>
#include <stdint.h>

#define LAZYJIT_WORDS 10

void *lazyjit_compile(const int64_t *words, size_t count);
int   lazyjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  lazyjit_release(void *handle);

#endif

