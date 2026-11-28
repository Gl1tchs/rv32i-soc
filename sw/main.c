#include "soc.h"

/* Blink period: 5 seconds at 27 MHz (500 ms ON, 4500 ms OFF) */
#define BLINK_PERIOD_CYCLES (5UL * CPU_CLK_HZ)
#define BLINK_ON_CYCLES (CPU_CLK_HZ / 2UL)

int main(void)
{
    uint32_t count = 1;

    volatile uint32_t factor = 2;

    led_write(0x00U);
    uart_puts("RV32I SoC ready (Tang Nano 20K, 27 MHz, 115200 8N1)\r\n");

    for (;;) {
        uint32_t period_start = TIMER_CYCLES;

        /* Turn on LED[0] and report blink over UART */
        led_write(0x01U);
        uart_puts("Blink #");
        uart_put_uint(count);
        uart_puts(" - LED ON\r\n");

        /* Keep LED on for 500 ms */
        while ((uint32_t)(TIMER_CYCLES - period_start) < BLINK_ON_CYCLES) {
        }

        /* Turn off LED[0] for the remainder of the 5-second period */
        led_write(0x00U);

        while ((uint32_t)(TIMER_CYCLES - period_start) < BLINK_PERIOD_CYCLES) {
        }

        vec4_i8 a = { { 1, 2, 3, 4 } };
        vec4_i8 b = { { 4, 3, 2, 1 } };

        uart_puts("VDOT4: ");
        uart_put_uint(vdot4(a, b));

        vec4_i8 sum = vadd4(a, b);
        uart_puts("\r\nVADD4: [");
        for (int i = 0; i < 4; i++) {
            uart_put_uint(sum.v[i]);
            if (i < 3)
                uart_puts(", ");
        }
        uart_puts("]\r\n");

        count = count * factor;
    }
}
