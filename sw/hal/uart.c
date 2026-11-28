#include "uart.h"

#include <stdarg.h>
#include <stddef.h>

#define NANOPRINTF_USE_FIELD_WIDTH_FORMAT_SPECIFIERS 1
#define NANOPRINTF_USE_PRECISION_FORMAT_SPECIFIERS 1
#define NANOPRINTF_USE_FLOAT_FORMAT_SPECIFIERS 0
#define NANOPRINTF_USE_LARGE_FORMAT_SPECIFIERS 0
#define NANOPRINTF_USE_BINARY_FORMAT_SPECIFIERS 1
#define NANOPRINTF_USE_WRITEBACK_FORMAT_SPECIFIERS 0
#define NANOPRINTF_USE_SMALL_FORMAT_SPECIFIERS 0

#define NANOPRINTF_IMPLEMENTATION
#include "nanoprintf.h"

static void uart_npf_putc(int c, void* ctx)
{
    (void)ctx;
    if (c == '\n') {
        uart_putc('\r');
    }
    uart_putc((char)c);
}

int uart_printf(const char* fmt, ...)
{
    va_list args;
    va_start(args, fmt);
    int n = npf_vpprintf(uart_npf_putc, NULL, fmt, args);
    va_end(args);
    return n;
}
