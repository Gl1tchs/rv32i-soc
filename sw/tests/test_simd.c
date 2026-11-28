#include "simd.h"
#include "soc.h"
#include "uart.h"

static uint32_t g_pass = 0;
static uint32_t g_fail = 0;

static void check_i32(const char* name, int32_t got, int32_t expected)
{
    if (got == expected) {
        g_pass++;
        uart_printf("[PASS] %s = %d\n", name, (int)got);
    } else {
        g_fail++;
        uart_printf("[FAIL] %s: got %d, expected %d\n", name, (int)got, (int)expected);
    }
}

static void check_u32(const char* name, uint32_t got, uint32_t expected)
{
    if (got == expected) {
        g_pass++;
        uart_printf("[PASS] %s = %u\n", name, (unsigned)got);
    } else {
        g_fail++;
        uart_printf("[FAIL] %s: got %u, expected %u\n", name, (unsigned)got, (unsigned)expected);
    }
}

static void check_vec4_i8(const char* name, vec4_i8 got, vec4_i8 expected)
{
    if (got.raw == expected.raw) {
        g_pass++;
        uart_printf("[PASS] %s = [%d, %d, %d, %d]\n", name,
            got.v[0], got.v[1], got.v[2], got.v[3]);
    } else {
        g_fail++;
        uart_printf("[FAIL] %s: got [%d, %d, %d, %d], expected [%d, %d, %d, %d]\n",
            name,
            got.v[0], got.v[1], got.v[2], got.v[3],
            expected.v[0], expected.v[1], expected.v[2], expected.v[3]);
    }
}

int main(void)
{
    led_write(0x00U);
    uart_printf("=== SIMD Self-Test ===\n");

    /* vdot4: signed 4x8-bit dot product */
    {
        vec4_i8 a = { { 1, 2, 3, 4 } };
        vec4_i8 b = { { 4, 3, 2, 1 } };
        check_i32("vdot4 positive", vdot4(a, b), 20);
    }
    {
        vec4_i8 a = { { -1, 2, -3, 4 } };
        vec4_i8 b = { { 5, -6, 7, -8 } };
        check_i32("vdot4 mixed signs", vdot4(a, b), -5 - 12 - 21 - 32);
    }
    {
        vec4_i8 a = { { -128, -128, -128, -128 } };
        vec4_i8 b = { { -128, -128, -128, -128 } };
        check_i32("vdot4 min*min", vdot4(a, b), 4 * 16384);
    }
    {
        vec4_i8 a = { { 127, -128, 127, -128 } };
        vec4_i8 b = { { 0, 0, 0, 0 } };
        check_i32("vdot4 zero", vdot4(a, b), 0);
    }

    /* vdot4u: unsigned 4x8-bit dot product */
    {
        vec4_u8 a = { { 1, 2, 3, 4 } };
        vec4_u8 b = { { 4, 3, 2, 1 } };
        check_u32("vdot4u basic", vdot4u(a, b), 20U);
    }
    {
        vec4_u8 a = { { 255, 255, 255, 255 } };
        vec4_u8 b = { { 255, 255, 255, 255 } };
        check_u32("vdot4u max*max", vdot4u(a, b), 4U * 255U * 255U);
    }
    {
        vec4_u8 a = { { 200, 150, 100, 50 } };
        vec4_u8 b = { { 2, 3, 4, 5 } };
        check_u32("vdot4u high bytes", vdot4u(a, b), 400U + 450U + 400U + 250U);
    }

    /* vadd4: lane-wise wrapping 4x8-bit addition */
    {
        vec4_i8 a = { { 1, 2, 3, 4 } };
        vec4_i8 b = { { 4, 3, 2, 1 } };
        vec4_i8 exp = { { 5, 5, 5, 5 } };
        check_vec4_i8("vadd4 basic", vadd4(a, b), exp);
    }
    {
        vec4_i8 a = { { 127, -128, -1, 100 } };
        vec4_i8 b = { { 1, -1, 1, 50 } };
        vec4_i8 exp = { { -128, 127, 0, -106 } };
        check_vec4_i8("vadd4 wrap", vadd4(a, b), exp);
    }

    uart_printf("=== Done: %u passed, %u failed ===\n", (unsigned)g_pass, (unsigned)g_fail);

    /* LEDs: all on if all passed, alternating pattern on failure */
    led_write(g_fail == 0U ? 0x3FU : 0x2AU);

    for (;;) {
    }
}
