#ifndef SOC_H
#define SOC_H

#include <stdint.h>

#define CPU_CLK_HZ 27000000UL

#define UART_TX_DATA (*(volatile uint32_t*)0x10000000UL)
#define UART_TX_BUSY (*(volatile uint32_t*)0x10000004UL)
#define GPIO_LED (*(volatile uint32_t*)0x10000008UL)
#define TIMER_CYCLES (*(volatile uint32_t*)0x1000000CUL)

static inline void led_write(uint32_t mask) { GPIO_LED = mask & 0x3FU; }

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

/* Print unsigned decimal without hardware divide (pure RV32I) */
static inline void uart_put_uint(uint32_t v)
{
    static const uint32_t pow10[10] = {
        1000000000U, 100000000U, 10000000U, 1000000U, 100000U,
        10000U, 1000U, 100U, 10U, 1U
    };
    int started = 0;
    for (int i = 0; i < 10; i++) {
        uint32_t p = pow10[i];
        uint32_t d = 0;
        while (v >= p) {
            v -= p;
            d++;
        }
        if (d != 0U || started || i == 9) {
            uart_putc((char)('0' + d));
            started = 1;
        }
    }
}

static inline void delay_cycles(uint32_t cycles)
{
    uint32_t start = TIMER_CYCLES;
    while ((uint32_t)(TIMER_CYCLES - start) < cycles) {
        /* busy-wait on hardware cycle counter */
    }
}

typedef union {
    int8_t v[4];
    int32_t raw;
} vec4_i8;

typedef union {
    uint8_t v[4];
    uint32_t raw;
} vec4_u8;

#define CUSTOM0_R(funct3, funct7, rd, rs1, rs2)                           \
    __asm__ volatile(".insn r 0x0B, " #funct3 ", " #funct7 ", %0, %1, %2" \
        : "=r"(rd) : "r"(rs1), "r"(rs2))

static inline int32_t vdot4(vec4_i8 a, vec4_i8 b)
{
    int32_t res;
    CUSTOM0_R(0b000, 0x00, res, a.raw, b.raw);
    return res;
}

static inline uint32_t vdot4u(vec4_u8 a, vec4_u8 b)
{
    uint32_t res;
    CUSTOM0_R(0b001, 0x00, res, a.raw, b.raw);
    return res;
}

static inline vec4_i8 vadd4(vec4_i8 a, vec4_i8 b)
{
    vec4_i8 out;
    CUSTOM0_R(0b010, 0x00, out.raw, a.raw, b.raw);
    return out;
}
#endif /* SOC_H */
