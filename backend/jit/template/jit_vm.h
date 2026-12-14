

#ifndef VEKTOR_JIT_VM_H
#define VEKTOR_JIT_VM_H

#include <stddef.h>
#include <stdint.h>

#define VKJIT_WORDS 10

void *vkjit_compile(const int64_t *words, size_t count);

int vkjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);

void vkjit_release(void *handle);

#endif
