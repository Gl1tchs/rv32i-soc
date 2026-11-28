#include "simd.h"
#include "soc.h"
#include "uart.h"

/* Blink period: 5 seconds at 27 MHz (500 ms ON, 4500 ms OFF) */
#define BLINK_PERIOD_CYCLES (5UL * CPU_CLK_HZ)
#define BLINK_ON_CYCLES (CPU_CLK_HZ / 2UL)

int main(void)
{
    uint32_t count = 1;

    led_write(0x00U);
    uart_printf("RV32I SoC ready (Tang Nano 20K, 27 MHz, 115200 8N1)\r\n");

    for (;;) {
        uint32_t period_start = TIMER_CYCLES;

        /* Turn on LED[0] and report blink over UART */
        led_write(0x01U);
        uart_printf("Blink #: %d - LED ON\r\n", count);

        /* Keep LED on for 500 ms */
        while ((uint32_t)(TIMER_CYCLES - period_start) < BLINK_ON_CYCLES) {
        }

        /* Turn off LED[0] for the remainder of the 5-second period */
        led_write(0x00U);

        while ((uint32_t)(TIMER_CYCLES - period_start) < BLINK_PERIOD_CYCLES) {
        }

        vec4_i8 a = { { 1, 2, 3, 4 } };
        vec4_i8 b = { { 4, 3, 2, 1 } };

        uart_printf("VDOT4: %d\r\n", vdot4(a, b));

        vec4_i8 sum = vadd4(a, b);
        uart_printf("VADD4: [%d, %d, %d, %d]\r\n", sum.v[0], sum.v[1], sum.v[2], sum.v[3]);

        const uint32_t scaled = (count * 100U) / 3U;
        uart_printf("COUNT / 3: %u.%02u\r\n", scaled / 100U, scaled % 100U);

        uart_printf("=========\r\n");

        count++;
    }
}
