#include <limits.h>
#include <stdint.h>

#include "soc.h"
#include "uart.h"

static uint32_t g_pass = 0;
static uint32_t g_fail = 0;

/* Use volatile inline asm so -O2 cannot constant-fold away RV32M instructions
 * and C undefined behavior (div by 0, INT32_MIN / -1) is avoided. */
static inline int32_t hw_mul(int32_t a, int32_t b)
{
    int32_t res;
    __asm__ volatile("mul %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline int32_t hw_mulh(int32_t a, int32_t b)
{
    int32_t res;
    __asm__ volatile("mulh %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline int32_t hw_mulhsu(int32_t a, uint32_t b)
{
    int32_t res;
    __asm__ volatile("mulhsu %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline uint32_t hw_mulhu(uint32_t a, uint32_t b)
{
    uint32_t res;
    __asm__ volatile("mulhu %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline int32_t hw_div(int32_t a, int32_t b)
{
    int32_t res;
    __asm__ volatile("div %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline uint32_t hw_divu(uint32_t a, uint32_t b)
{
    uint32_t res;
    __asm__ volatile("divu %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline int32_t hw_rem(int32_t a, int32_t b)
{
    int32_t res;
    __asm__ volatile("rem %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static inline uint32_t hw_remu(uint32_t a, uint32_t b)
{
    uint32_t res;
    __asm__ volatile("remu %0, %1, %2" : "=r"(res) : "r"(a), "r"(b));
    return res;
}

static void check_i32(const char* name, int32_t got, int32_t expected)
{
    if (got == expected) {
        g_pass++;
        uart_printf("[PASS] %s = %d (0x%08x)\n", name, (int)got, (unsigned)got);
    } else {
        g_fail++;
        uart_printf("[FAIL] %s: got %d (0x%08x), expected %d (0x%08x)\n",
            name, (int)got, (unsigned)got, (int)expected, (unsigned)expected);
    }
}

static void check_u32(const char* name, uint32_t got, uint32_t expected)
{
    if (got == expected) {
        g_pass++;
        uart_printf("[PASS] %s = %u (0x%08x)\n", name, (unsigned)got, (unsigned)got);
    } else {
        g_fail++;
        uart_printf("[FAIL] %s: got %u (0x%08x), expected %u (0x%08x)\n",
            name, (unsigned)got, (unsigned)got, (unsigned)expected, (unsigned)expected);
    }
}

int main(void)
{
    led_write(0x00U);
    uart_printf("=== RV32M Mul/Div Self-Test ===\n");

    /* MUL: low 32 bits */
    check_i32("mul 6 * 7", hw_mul(6, 7), 42);
    check_i32("mul -6 * 7", hw_mul(-6, 7), -42);
    check_i32("mul -6 * -7", hw_mul(-6, -7), 42);
    check_i32("mul wrap 0x10000^2", hw_mul(0x10000, 0x10000), 0);
    check_i32("mul 0x10001^2 low", hw_mul(0x10001, 0x10001), 0x00020001);

    /* MULH: signed x signed upper 32 bits */
    check_i32("mulh 0x40000000 * 4", hw_mulh(0x40000000, 4), 1);
    check_i32("mulh -0x40000000 * 4", hw_mulh(-0x40000000, 4), -1);
    check_i32("mulh -0x40000000 * -4", hw_mulh(-0x40000000, -4), 1);
    check_i32("mulh INT32_MIN^2", hw_mulh(INT32_MIN, INT32_MIN), 0x40000000);
    check_i32("mulh -1 * 1", hw_mulh(-1, 1), -1);

    /* MULHSU: signed x unsigned upper 32 bits */
    check_i32("mulhsu 1 * 0xFFFFFFFF", hw_mulhsu(1, 0xFFFFFFFFU), 0);
    check_i32("mulhsu 2 * 0x80000000", hw_mulhsu(2, 0x80000000U), 1);
    check_i32("mulhsu -1 * 0xFFFFFFFF", hw_mulhsu(-1, 0xFFFFFFFFU), -1);
    check_i32("mulhsu -2 * 0x80000000", hw_mulhsu(-2, 0x80000000U), -1);
    check_i32("mulhsu INT32_MIN * 2", hw_mulhsu(INT32_MIN, 2U), -1);

    /* MULHU: unsigned x unsigned upper 32 bits */
    check_u32("mulhu 0x80000000 * 2", hw_mulhu(0x80000000U, 2U), 1U);
    check_u32("mulhu 0xFFFFFFFF^2", hw_mulhu(0xFFFFFFFFU, 0xFFFFFFFFU), 0xFFFFFFFEU);
    check_u32("mulhu 0x10000^2", hw_mulhu(0x10000U, 0x10000U), 1U);

    /* DIV: signed division */
    check_i32("div 100 / 7", hw_div(100, 7), 14);
    check_i32("div -100 / 7", hw_div(-100, 7), -14);
    check_i32("div 100 / -7", hw_div(100, -7), -14);
    check_i32("div -100 / -7", hw_div(-100, -7), 14);
    check_i32("div 42 / 0", hw_div(42, 0), -1);
    check_i32("div -42 / 0", hw_div(-42, 0), -1);
    check_i32("div INT32_MIN / -1", hw_div(INT32_MIN, -1), INT32_MIN);
    check_i32("div INT32_MIN / 2", hw_div(INT32_MIN, 2), -0x40000000);

    /* DIVU: unsigned division */
    check_u32("divu 100 / 7", hw_divu(100U, 7U), 14U);
    check_u32("divu 0xFFFFFFFF / 2", hw_divu(0xFFFFFFFFU, 2U), 0x7FFFFFFFU);
    check_u32("divu 0x80000000 / 0x10000", hw_divu(0x80000000U, 0x10000U), 0x8000U);
    check_u32("divu 42 / 0", hw_divu(42U, 0U), 0xFFFFFFFFU);

    /* REM: signed remainder */
    check_i32("rem 100 % 7", hw_rem(100, 7), 2);
    check_i32("rem -100 % 7", hw_rem(-100, 7), -2);
    check_i32("rem 100 % -7", hw_rem(100, -7), 2);
    check_i32("rem -100 % -7", hw_rem(-100, -7), -2);
    check_i32("rem 42 % 0", hw_rem(42, 0), 42);
    check_i32("rem -42 % 0", hw_rem(-42, 0), -42);
    check_i32("rem INT32_MIN % -1", hw_rem(INT32_MIN, -1), 0);

    /* REMU: unsigned remainder */
    check_u32("remu 100 % 7", hw_remu(100U, 7U), 2U);
    check_u32("remu 0xFFFFFFFF % 10", hw_remu(0xFFFFFFFFU, 10U), 5U);
    check_u32("remu 42 % 0", hw_remu(42U, 0U), 42U);

    /* Back-to-back div + rem to exercise consecutive div_unit stalls */
    {
        int32_t q, r;
        int32_t a = 123456;
        int32_t b = 123;
        __asm__ volatile(
            "div %0, %2, %3\n\t"
            "rem %1, %2, %3\n\t"
            : "=&r"(q), "=r"(r)
            : "r"(a), "r"(b));
        check_i32("back-to-back div 123456/123", q, 1003);
        check_i32("back-to-back rem 123456%123", r, 87);
    }

    uart_printf("=== Done: %u passed, %u failed ===\n", (unsigned)g_pass, (unsigned)g_fail);

    /* LEDs: all on if all passed, alternating pattern on failure */
    led_write(g_fail == 0U ? 0x3FU : 0x2AU);

    for (;;) {
    }
}
