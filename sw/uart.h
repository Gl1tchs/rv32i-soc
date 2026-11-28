#pragma once

#include <stdint.h>

#define UART_TX_DATA (*(volatile uint32_t*)0x10000000UL)
#define UART_TX_BUSY (*(volatile uint32_t*)0x10000004UL)

#define NANOPRINTF_USE_FIELD_WIDTH_FORMAT_SPECIFIERS 1
#define NANOPRINTF_USE_PRECISION_FORMAT_SPECIFIERS 1
#define NANOPRINTF_USE_FLOAT_FORMAT_SPECIFIERS 0
#define NANOPRINTF_USE_LARGE_FORMAT_SPECIFIERS 0
#define NANOPRINTF_USE_BINARY_FORMAT_SPECIFIERS 1
#define NANOPRINTF_USE_WRITEBACK_FORMAT_SPECIFIERS 0
#define NANOPRINTF_USE_SMALL_FORMAT_SPECIFIERS 0

#define NANOPRINTF_IMPLEMENTATION

#include "nanoprintf.h"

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

static void uart_npf_putc(int c, void* ctx)
{
    (void)ctx;
    if (c == '\n') {
        uart_putc('\r');
    }
    uart_putc((char)c);
}

static int uart_printf(const char* fmt, ...)
{
    va_list args;
    va_start(args, fmt);
    int n = npf_vpprintf(uart_npf_putc, NULL, fmt, args);
    va_end(args);
    return n;
}
