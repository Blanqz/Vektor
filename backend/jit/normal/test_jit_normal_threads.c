#include <stdint.h>
#include <stdio.h>
#include "jit_normal.h"
#include "../testing/jit_ref.h"
#define LC_NAME "normal"
#define LC_WORDS NKJIT_WORDS
#define LC_COMPILE nkjit_compile
#define LC_RUN nkjit_run
#define LC_RELEASE nkjit_release
#include "../testing/cache_threads.inc"
