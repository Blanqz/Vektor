#ifndef VEKTOR_JIT_osr_VM_H
#define VEKTOR_JIT_osr_VM_H

#include <stddef.h>
#include <stdint.h>

#define OSRJIT_WORDS 10

void *osrjit_compile(const int64_t *words, size_t count);
int   osrjit_run(void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);
void  osrjit_release(void *handle);

#endif





