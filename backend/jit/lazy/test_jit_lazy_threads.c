#include <stdint.h>
#include <stdio.h>
#include "jit_lazy.h"
#include "../testing/jit_ref.h"
#define LC_NAME "lazy"
#define LC_WORDS LAZYJIT_WORDS
#define LC_COMPILE lazyjit_compile
#define LC_RUN lazyjit_run
#define LC_RELEASE lazyjit_release
#include "../testing/cache_threads.inc"
