#include <stdint.h>

int vektor_mark_test_and_set(uint8_t *p)
{
    return __atomic_exchange_n(p, (uint8_t)1, __ATOMIC_ACQ_REL) == 0;
}
