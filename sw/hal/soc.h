#pragma once

#include <stdint.h>

#define CPU_CLK_HZ 27000000UL

/* MMIO peripheral register map */
#define MMIO_BASE     0x10000000UL

#define UART_TX_DATA  (*(volatile uint32_t*)(MMIO_BASE + 0x00UL))
#define UART_TX_BUSY  (*(volatile uint32_t*)(MMIO_BASE + 0x04UL))
#define GPIO_LED      (*(volatile uint32_t*)(MMIO_BASE + 0x08UL))
#define TIMER_CYCLES  (*(volatile uint32_t*)(MMIO_BASE + 0x0CUL))
#define UART_RX_DATA  (*(volatile uint32_t*)(MMIO_BASE + 0x10UL))
#define UART_RX_VALID (*(volatile uint32_t*)(MMIO_BASE + 0x14UL))
#define BOOT_STATUS   (*(volatile uint32_t*)(MMIO_BASE + 0x18UL))

static inline void led_write(uint32_t mask) { GPIO_LED = mask & 0x3FU; }

static inline void delay_cycles(uint32_t cycles)
{
    uint32_t start = TIMER_CYCLES;
    while ((uint32_t)(TIMER_CYCLES - start) < cycles) {
        /* busy-wait on hardware cycle counter */
    }
}
