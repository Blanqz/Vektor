

#include "jit_template.h"
#include "jit_vm.h"

#include <stdio.h>
#include <string.h>

static int passed = 0, failed = 0;

#define CHECK(cond, ...)                                         \
    do {                                                         \
        if (cond) {                                              \
            passed++;                                            \
        } else {                                                 \
            failed++;                                            \
            fprintf(stderr, "FAIL %s:%d: ", __FILE__, __LINE__); \
            fprintf(stderr, __VA_ARGS__);                        \
            fprintf(stderr, "\n");                               \
        }                                                        \
    } while (0)

static uint64_t box(int64_t v)
{
    return ((uint64_t)v << 3) | JIT_TAG_INT;
}
static int64_t unbox(uint64_t w)
{
    return (int64_t)w >> 3;
}

#define INSTR(...)  \
    (JitInstr)      \
    {               \
        __VA_ARGS__ \
    }

static int
run_compiled(JitFunc *f, uint64_t *regs, uint64_t *out, uint64_t *regs_init, size_t nregs)
{
    uint64_t scratch[16];
    memcpy(scratch, regs_init, nregs * sizeof *scratch);
    int r1 = jit_execute(f, scratch, out);
    CHECK(r1 == JIT_NOT_RUN, "first call should be interpreted, got %d", r1);
    memcpy(regs, regs_init, nregs * sizeof *regs);
    return jit_execute(f, regs, out);
}

static void test_sum_loop(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 0),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 0),
        INSTR(.op = JOP_CONST, .dst = 2, .imm = 100),
        INSTR(.op = JOP_CONST, .dst = 3, .imm = 1),
        INSTR(.op = JOP_LABEL),
        INSTR(.op = JOP_ICMP, .dst = 4, .src1 = 1, .src2 = 2, .cmp = JCMP_LT),
        INSTR(.op = JOP_BR, .src1 = 4, .target = 8),
        INSTR(.op = JOP_JMP, .target = 11),
        INSTR(.op = JOP_ADD_INT, .dst = 0, .src1 = 0, .src2 = 1),
        INSTR(.op = JOP_ADD_INT, .dst = 1, .src1 = 1, .src2 = 3),
        INSTR(.op = JOP_JMP, .target = 4),
        INSTR(.op = JOP_MOVE, .dst = 5, .src1 = 0),
        INSTR(.op = JOP_RET, .src1 = 5),
    };
    JitFunc f;
    jit_init(&f, prog, sizeof prog / sizeof prog[0]);
    uint64_t regs[16] = {0}, out[2] = {0};
    int      rc = jit_execute(&f, regs, out);
    CHECK(rc == JIT_NOT_RUN, "cold call returned %d", rc);
    memset(regs, 0, sizeof regs);
    rc = jit_execute(&f, regs, out);
    CHECK(rc == JIT_RETURNED, "sum loop returned %d", rc);
    CHECK(f.state == JIT_COMPILED, "sum loop not compiled");
    CHECK(unbox(out[0]) == 4950, "sum 0..99 = %lld, want 4950", (long long)unbox(out[0]));
    jit_free(&f);
}

static void test_sub_and_mul(void)
{
    static const JitInstr sub[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 5),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 7),
        INSTR(.op = JOP_SUB_INT, .dst = 2, .src1 = 0, .src2 = 1),
        INSTR(.op = JOP_RET, .src1 = 2),
    };
    static const JitInstr mul[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = -3),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 4),
        INSTR(.op = JOP_MUL_INT, .dst = 2, .src1 = 0, .src2 = 1),
        INSTR(.op = JOP_RET, .src1 = 2),
    };
    uint64_t init[1] = {0}, regs[4], out[2];
    JitFunc  f;

    jit_init(&f, sub, 4);
    CHECK(run_compiled(&f, regs, out, init, 0) == JIT_RETURNED, "sub did not return");
    CHECK(unbox(out[0]) == -2, "5 - 7 = %lld", (long long)unbox(out[0]));
    jit_free(&f);

    jit_init(&f, mul, 4);
    CHECK(run_compiled(&f, regs, out, init, 0) == JIT_RETURNED, "mul did not return");
    CHECK(unbox(out[0]) == -12, "-3 * 4 = %lld", (long long)unbox(out[0]));
    jit_free(&f);
}

static void test_add_overflow_deopts(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 1LL << 59),
        INSTR(.op = JOP_ADD_INT, .dst = 1, .src1 = 0, .src2 = 0),
        INSTR(.op = JOP_RET, .src1 = 1),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    uint64_t regs[4], out[2], init[1] = {0};
    int      rc = run_compiled(&f, regs, out, init, 0);
    CHECK(rc == JIT_DEOPT, "overflow add returned %d, want DEOPT", rc);
    CHECK(out[0] == 1, "deopt index %llu, want 1", (unsigned long long)out[0]);
    CHECK(regs[0] == box(1LL << 59), "register written before deopt is wrong");
    jit_free(&f);
}

static void test_negative_boundary_deopts(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = JIT_INT_MIN),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = -1),
        INSTR(.op = JOP_SUB_INT, .dst = 2, .src1 = 0, .src2 = 1),
        INSTR(.op = JOP_ADD_INT, .dst = 3, .src1 = 0, .src2 = 1),
        INSTR(.op = JOP_RET, .src1 = 3),
    };
    JitFunc f;
    jit_init(&f, prog, 5);
    uint64_t regs[8], out[2], init[1] = {0};
    int      rc = run_compiled(&f, regs, out, init, 0);
    CHECK(rc == JIT_DEOPT && out[0] == 3,
          "negative overflow: rc=%d idx=%llu",
          rc,
          (unsigned long long)out[0]);
    CHECK(unbox(regs[2]) == JIT_INT_MIN + 1, "boundary subtraction result wrong");
    jit_free(&f);
}

static void test_mul_overflow_deopts(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 1LL << 30),
        INSTR(.op = JOP_MUL_INT, .dst = 1, .src1 = 0, .src2 = 0),
        INSTR(.op = JOP_RET, .src1 = 1),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    uint64_t regs[4], out[2], init[1] = {0};
    int      rc = run_compiled(&f, regs, out, init, 0);
    CHECK(rc == JIT_DEOPT && out[0] == 1,
          "mul overflow: rc=%d idx=%llu",
          rc,
          (unsigned long long)out[0]);
    jit_free(&f);
}

static void test_non_int_operand_deopts(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_ADD_INT, .dst = 2, .src1 = 0, .src2 = 1),
        INSTR(.op = JOP_RET, .src1 = 2),
    };
    JitFunc f;
    jit_init(&f, prog, 2);
    uint64_t regs[4], out[2];
    uint64_t init[4] = {JIT_TRUE, box(1), 0, 0};
    int      rc      = run_compiled(&f, regs, out, init, 4);
    CHECK(rc == JIT_DEOPT && out[0] == 0,
          "bool operand: rc=%d idx=%llu",
          rc,
          (unsigned long long)out[0]);
    jit_free(&f);
}

static void test_branch_on_non_bool_deopts(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_BR, .src1 = 0, .target = 2),
        INSTR(.op = JOP_RET, .src1 = 0),
        INSTR(.op = JOP_RET, .src1 = 0),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    uint64_t regs[2], out[2];
    uint64_t init[2] = {box(5), 0};
    int      rc      = run_compiled(&f, regs, out, init, 2);
    CHECK(rc == JIT_DEOPT && out[0] == 0,
          "branch on int: rc=%d idx=%llu",
          rc,
          (unsigned long long)out[0]);
    jit_free(&f);
}

static void test_unsupported_is_rejected(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 1),
        INSTR(.op = JOP_UNSUPPORTED),
        INSTR(.op = JOP_RET, .src1 = 0),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    uint64_t regs[2], out[2] = {0};
    jit_execute(&f, regs, out);
    int rc = jit_execute(&f, regs, out);
    CHECK(rc == JIT_NOT_RUN && f.state == JIT_REJECTED, "unsupported op was not rejected");
    jit_free(&f);
}

static int run_with_ctx(JitFunc *f, uint64_t *regs, uint64_t *out, int64_t reductions, int64_t gc)
{
    JitCtx ctx = {reductions, gc, 0};
    return jit_run(f, regs, out, &ctx);
}

static void test_budget_exhaustion_deopts_before_instruction(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 7),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 8),
        INSTR(.op = JOP_RET, .src1 = 1),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    CHECK(jit_compile(&f) == 0, "budget test: compile failed");
    uint64_t regs[4] = {0}, out[2] = {0};
    int      rc = run_with_ctx(&f, regs, out, 2, 0);
    CHECK(rc == JIT_DEOPT && out[0] == 2,
          "budget: rc=%d idx=%llu, want DEOPT at 2",
          rc,
          (unsigned long long)out[0]);
    CHECK(unbox(regs[0]) == 7 && unbox(regs[1]) == 8,
          "budget: registers before the exit are wrong");
    jit_free(&f);
}

static void test_budget_is_charged_per_instruction(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 1),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 2),
        INSTR(.op = JOP_RET, .src1 = 1),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    CHECK(jit_compile(&f) == 0, "charge test: compile failed");
    uint64_t regs[4] = {0}, out[2] = {0};
    JitCtx   ctx = {10, 0, 0};
    CHECK(jit_run(&f, regs, out, &ctx) == JIT_RETURNED, "charge test: did not return");
    CHECK(ctx.reductions == 7,
          "charge: 3 instructions from 10 left %lld, want 7",
          (long long)ctx.reductions);
    jit_free(&f);
}

static void test_gc_pending_deopts_at_flagged_instruction(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 3),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 4, .safepoint = 1),
        INSTR(.op = JOP_RET, .src1 = 1),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    CHECK(jit_compile(&f) == 0, "gc test: compile failed");
    uint64_t regs[4] = {0}, out[2] = {0};
    JitCtx   ctx = {100, 1, 0};
    int      rc  = jit_run(&f, regs, out, &ctx);
    CHECK(rc == JIT_DEOPT && out[0] == 1,
          "gc: rc=%d idx=%llu, want DEOPT at 1",
          rc,
          (unsigned long long)out[0]);
    CHECK(ctx.reductions == 99,
          "gc: charged %lld, want 99 (only the first instruction)",
          (long long)(100 - ctx.reductions));
    jit_free(&f);
}

static void test_explicit_safepoint_is_free(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_SAFEPOINT),
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 9),
        INSTR(.op = JOP_RET, .src1 = 0),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    CHECK(jit_compile(&f) == 0, "safepoint test: compile failed");
    uint64_t regs[2] = {0}, out[2] = {0};
    JitCtx   ctx = {10, 0, 0};
    CHECK(jit_run(&f, regs, out, &ctx) == JIT_RETURNED, "safepoint: did not return");
    CHECK(ctx.reductions == 8,
          "explicit safepoint charged reductions: left %lld, want 8",
          (long long)ctx.reductions);
    CHECK(unbox(out[0]) == 9, "safepoint: wrong return value");
    jit_free(&f);
}

static void test_branch_false_target(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_BR, .src1 = 0, .target = 1, .has_false = 1, .target_f = 3),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 111),
        INSTR(.op = JOP_RET, .src1 = 1),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 222),
        INSTR(.op = JOP_RET, .src1 = 1),
    };
    JitFunc f;
    jit_init(&f, prog, 5);
    CHECK(jit_compile(&f) == 0, "branch test: compile failed");
    uint64_t regs[4], out[2];
    uint64_t t_init[2] = {JIT_TRUE, 0}, f_init[2] = {JIT_FALSE, 0};
    memcpy(regs, t_init, sizeof t_init);
    CHECK(jit_run(&f, regs, out, &(JitCtx){100, 0, 0}) == JIT_RETURNED && unbox(out[0]) == 111,
          "branch: true path");
    memcpy(regs, f_init, sizeof f_init);
    CHECK(jit_run(&f, regs, out, &(JitCtx){100, 0, 0}) == JIT_RETURNED && unbox(out[0]) == 222,
          "branch: false path");
    jit_free(&f);
}

static void test_ret_without_value_is_zero(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_RET, .src1 = -1),
    };
    JitFunc f;
    jit_init(&f, prog, 1);
    CHECK(jit_compile(&f) == 0, "ret test: compile failed");
    uint64_t regs[1] = {0}, out[2] = {0};
    CHECK(jit_run(&f, regs, out, &(JitCtx){10, 0, 0}) == JIT_RETURNED, "ret: did not return");
    CHECK(out[0] == box(0),
          "ret without value: out = %llx, want small int 0",
          (unsigned long long)out[0]);
    jit_free(&f);
}

static void test_bridge_round_trip(void)
{
    enum { N = 12 };
    int64_t w[N * VKJIT_WORDS] = {0};
#define W(i, op_, dst_, src1_, src2_, imm_, cmp_, target_, hf, tf, sp) \
    do {                                                               \
        int64_t *x = &w[(i) * VKJIT_WORDS];                            \
        x[0]       = (op_);                                            \
        x[1]       = (dst_);                                           \
        x[2]       = (src1_);                                          \
        x[3]       = (src2_);                                          \
        x[4]       = (imm_);                                           \
        x[5]       = (cmp_);                                           \
        x[6]       = (target_);                                        \
        x[7]       = (hf);                                             \
        x[8]       = (tf);                                             \
        x[9]       = (sp);                                             \
    } while (0)
    W(0, JOP_CONST, 0, 0, 0, 0, 0, 0, 0, 0, 0);
    W(1, JOP_CONST, 1, 0, 0, 0, 0, 0, 0, 0, 0);
    W(2, JOP_CONST, 2, 0, 0, 100, 0, 0, 0, 0, 0);
    W(3, JOP_CONST, 3, 0, 0, 1, 0, 0, 0, 0, 0);
    W(4, JOP_LABEL, 0, 0, 0, 0, 0, 0, 0, 0, 0);
    W(5, JOP_ICMP, 4, 1, 2, 0, JCMP_LT, 0, 0, 0, 0);
    W(6, JOP_BR, 0, 4, 0, 0, 0, 8, 0, 0, 0);
    W(7, JOP_JMP, 0, 0, 0, 0, 0, 11, 0, 0, 0);
    W(8, JOP_ADD_INT, 0, 0, 1, 0, 0, 0, 0, 0, 0);
    W(9, JOP_ADD_INT, 1, 1, 3, 0, 0, 0, 0, 0, 1);
    W(10, JOP_JMP, 0, 0, 0, 0, 0, 4, 0, 0, 0);
    W(11, JOP_RET, 0, 0, 0, 0, 0, 0, 0, 0, 0);
#undef W
    void *h = vkjit_compile(w, 12);
    CHECK(h != NULL, "bridge: compile rejected a valid function");
    if (!h) {
        return;
    }
    uint64_t regs[8] = {0}, out[2] = {0};
    int64_t  ctx[3] = {100000, 0, 0};   /* reductions, gc_pending, start */
    int      rc     = vkjit_run(h, regs, out, ctx);
    CHECK(rc == JIT_RETURNED && unbox(out[0]) == 4950,
          "bridge: rc=%d sum=%lld",
          rc,
          (long long)unbox(out[0]));
    CHECK(ctx[0] < 100000, "bridge: no reductions were charged");
    vkjit_release(h);
}

static void test_entry_at_later_instruction(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 5),
        INSTR(.op = JOP_CONST, .dst = 1, .imm = 6),
        INSTR(.op = JOP_ADD_INT, .dst = 2, .src1 = 0, .src2 = 1),
        INSTR(.op = JOP_RET, .src1 = 2),
    };
    JitFunc f;
    jit_init(&f, prog, 4);
    CHECK(jit_compile(&f) == 0, "entry test: compile failed");
    uint64_t regs[4] = {box(40), 0, 0, 0}, out[2] = {0};
    JitCtx   ctx = {100, 0, 1};
    CHECK(jit_run(&f, regs, out, &ctx) == JIT_RETURNED, "entry: did not return");
    CHECK(unbox(out[0]) == 46,
          "entry at 1: result %lld, want 46 (40 + 6)",
          (long long)unbox(out[0]));
    CHECK(ctx.reductions == 97,
          "entry at 1: charged %lld, want 3",
          (long long)(100 - ctx.reductions));
    jit_free(&f);
}

static void test_entry_past_end_deopts(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 1),
        INSTR(.op = JOP_RET, .src1 = 0),
    };
    JitFunc f;
    jit_init(&f, prog, 2);
    CHECK(jit_compile(&f) == 0, "past-end test: compile failed");
    uint64_t regs[2] = {0}, out[2] = {0};
    JitCtx   ctx = {100, 0, 7};
    CHECK(jit_run(&f, regs, out, &ctx) == JIT_DEOPT && out[0] == 7,
          "start past end must deopt at that index");
    jit_free(&f);
}

static void test_guard_deopt_refunds_reduction(void)
{
    static const JitInstr prog[] = {
        INSTR(.op = JOP_CONST, .dst = 0, .imm = 1LL << 59),
        INSTR(.op = JOP_ADD_INT, .dst = 1, .src1 = 0, .src2 = 0),
        INSTR(.op = JOP_RET, .src1 = 1),
    };
    JitFunc f;
    jit_init(&f, prog, 3);
    CHECK(jit_compile(&f) == 0, "refund test: compile failed");
    uint64_t regs[4] = {0}, out[2] = {0};
    JitCtx   ctx = {100, 0, 0};
    int      rc  = jit_run(&f, regs, out, &ctx);
    CHECK(rc == JIT_DEOPT && out[0] == 1, "refund: rc=%d idx=%llu", rc, (unsigned long long)out[0]);
    CHECK(ctx.reductions == 99,
          "guard deopt: reductions %lld, want 99 (the add's charge refunded)",
          (long long)ctx.reductions);
    jit_free(&f);
}

int main(void)
{
    test_sum_loop();
    test_sub_and_mul();
    test_add_overflow_deopts();
    test_negative_boundary_deopts();
    test_mul_overflow_deopts();
    test_non_int_operand_deopts();
    test_branch_on_non_bool_deopts();
    test_unsupported_is_rejected();
    test_budget_exhaustion_deopts_before_instruction();
    test_budget_is_charged_per_instruction();
    test_gc_pending_deopts_at_flagged_instruction();
    test_explicit_safepoint_is_free();
    test_branch_false_target();
    test_ret_without_value_is_zero();
    test_bridge_round_trip();
    test_entry_at_later_instruction();
    test_entry_past_end_deopts();
    test_guard_deopt_refunds_reduction();
    printf("%d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
