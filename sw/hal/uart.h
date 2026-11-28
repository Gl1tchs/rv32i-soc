#pragma once

#include <stdint.h>

#include "soc.h"

static inline void uart_putc(char c)
{
    while (UART_TX_BUSY & 1U) {
        /* wait for transmitter idle */
    }
    UART_TX_DATA = (uint32_t)(uint8_t)c;
}

static inline void uart_puts(const char* s)
{
    while (*s != '\0') {
        uart_putc(*s++);
    }
}

static inline int uart_rx_ready(void) { return (int)(UART_RX_VALID & 1U); }

static inline char uart_getc(void)
{
    while (!uart_rx_ready()) {
        /* wait for incoming byte */
    }
    return (char)(UART_RX_DATA & 0xFFU);
}

int uart_printf(const char* fmt, ...) __attribute__((format(printf, 1, 2)));
