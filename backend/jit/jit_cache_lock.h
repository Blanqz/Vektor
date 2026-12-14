#ifndef VEKTOR_JIT_CACHE_LOCK_H
#define VEKTOR_JIT_CACHE_LOCK_H

#include <stdatomic.h>

#if defined(_WIN32)
#include <windows.h>
#define JITCACHE_YIELD() SwitchToThread()
#else
#include <sched.h>
#define JITCACHE_YIELD() sched_yield()
#endif

typedef struct {
    atomic_flag held;
} JitCacheLock;

#define JITCACHE_LOCK_INIT { ATOMIC_FLAG_INIT }

static inline void jitcache_lock(JitCacheLock *l)
{
    while (atomic_flag_test_and_set_explicit(&l->held, memory_order_acquire)) {
        JITCACHE_YIELD();
    }
}

static inline void jitcache_unlock(JitCacheLock *l)
{
    atomic_flag_clear_explicit(&l->held, memory_order_release);
}

#endif
