#include "jit_alt.h"
#include <stdio.h>
#include <string.h>
#define TAG(v) ((((uint64_t)(int64_t)(v)) << 3) | 1u)
static int fails = 0;
static void check(const char *what, int b, int64_t *w, size_t n, uint64_t *regs, int expect_rc, uint64_t expect_out, int has_out) {
    void *h = jitalt_compile(b, w, n);
    if (!h) { printf("%s backend %d: REJECTED\n", what, b); fails++; return; }
    uint64_t out[1] = {0xdead};
    int64_t ctx[5] = {1000, 0, 0, 0, 0};
    int rc = jitalt_run(b, h, regs, out, ctx);
    int ok = rc == expect_rc && (!has_out || out[0] == expect_out);
    if (!ok) { fails++; }
    printf("%s backend %d: rc=%d out=%llu (want rc=%d out=%llu) %s\n", what, b, rc,
           (unsigned long long)out[0], expect_rc, (unsigned long long)expect_out, ok ? "OK" : "WRONG");
}
int main(void) {
    int64_t divw[2*10] = {13,2,0,1,0,0,0,0,0,0,  9,0,2,0,0,0,0,0,0,0};
    int64_t modw[2*10] = {14,2,0,1,0,0,0,0,0,0,  9,0,2,0,0,0,0,0,0,0};
    int64_t boolw[2*10] = {11,2,0,0,1,0,0,0,0,0,  9,0,2,0,0,0,0,0,0,0};
    int64_t nonew[2*10] = {12,2,0,0,0,0,0,0,0,0,  9,0,2,0,0,0,0,0,0,0};
    int64_t min1w[2*10] = {13,2,0,1,0,0,0,0,0,0,  9,0,2,0,0,0,0,0,0,0};
    for (int b = 1; b <= 6; b++) {
        uint64_t r[4];
        r[0]=TAG(-7); r[1]=TAG(2); check("div -7/2", b, divw, 2, r, 0, TAG(-3), 1);
        r[0]=TAG(-7); r[1]=TAG(2); check("mod -7%2", b, modw, 2, r, 0, TAG(-1), 1);
        r[0]=TAG(7);  r[1]=TAG(0); check("div by zero", b, divw, 2, r, 1, 0, 0);
        r[0]=TAG(5);  r[1]=TAG(0); check("mod by zero", b, modw, 2, r, 1, 0, 0);
        r[0]=TAG(7);  r[1]=TAG(-1);check("div by -1", b, divw, 2, r, 0, TAG(-7), 1);
        r[0]=TAG(-(1LL<<60)); r[1]=TAG(-1); check("min/-1 overflow", b, divw, 2, r, 1, 0, 0);
        r[0]=TAG(-(1LL<<60)); r[1]=TAG(-1); check("min mod -1", b, modw, 2, r, 0, TAG(0), 1);
        r[0]=0; r[1]=0; check("const bool true", b, boolw, 2, r, 0, 10, 1);
        r[0]=0; r[1]=0; check("const none", b, nonew, 2, r, 0, 0x8000000000000002ULL, 1);
    }
    printf("%s\n", fails ? "FAILURES" : "ALL OK");
    return fails != 0;
}
