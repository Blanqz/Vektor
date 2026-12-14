#ifndef VEKTOR_JIT_ALT_H
#define VEKTOR_JIT_ALT_H

#include <stddef.h>
#include <stdint.h>

#define JITALT_TEMPLATE 1
#define JITALT_LAZY     2
#define JITALT_METHOD   3
#define JITALT_NORMAL   4
#define JITALT_PRE      5
#define JITALT_OSR      6

void *jitalt_compile(int backend, const int64_t *words, size_t count);

int jitalt_run(int backend, void *handle, uint64_t *regs, uint64_t *out, int64_t *ctx);

void  jitalt_publish(void **slot, void *handle);
void *jitalt_load(void **slot);

void jitalt_install_float(int (*step)(void *env, int64_t op, uint64_t a, uint64_t b, uint64_t *out));

void jitalt_install_objects(int (*step)(void *env, int64_t idx, int64_t *ctx));

int jitalt_object_step(void *ctx, int64_t idx);

void jitalt_install_calls(int (*enter)(void *env, int64_t idx, int64_t *ctx, void **res),
                          uint64_t *(*leave)(void *env, int64_t *ctx, uint64_t value),
                          void (*resume)(void *env, int64_t pc),
                          int (*funcref)(void *env, int64_t idx));

int jitalt_funcref(void *ctx, int64_t idx);

void jitalt_set_backend(int backend);

int jitalt_call(void *ctx, int64_t idx, uint64_t **win);

int jitalt_float_step(void *ctx, int64_t op, uint64_t a, uint64_t b, uint64_t *out);

#endif
