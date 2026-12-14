#include <stdint.h>
#include <stdio.h>
#include "jit_pre.h"
#include "../testing/jit_ref.h"
#define LC_NAME "pre"
#define LC_WORDS PREJIT_WORDS
#define LC_COMPILE prejit_compile
#define LC_RUN prejit_run
#define LC_RELEASE prejit_release
#include "../testing/cache_threads.inc"
