#pragma once

#include <stdint.h>

#define CPU_CLK_HZ 27000000UL

#define GPIO_LED (*(volatile uint32_t*)0x10000008UL)
#define TIMER_CYCLES (*(volatile uint32_t*)0x1000000CUL)

static inline void led_write(uint32_t mask) { GPIO_LED = mask & 0x3FU; }

static inline void delay_cycles(uint32_t cycles)
{
    uint32_t start = TIMER_CYCLES;
    while ((uint32_t)(TIMER_CYCLES - start) < cycles) {
        /* busy-wait on hardware cycle counter */
    }
}
