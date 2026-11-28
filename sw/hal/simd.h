#pragma once

#include <stdint.h>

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
