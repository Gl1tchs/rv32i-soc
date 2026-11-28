#include <stdint.h>

#include "soc.h"
#include "uart.h"

#define IMEM_BASE       0x00000000UL
#define IMEM_MAX_BYTES  (4096UL * 4UL)
#define NOP_INST        0x00000013UL

/* 1-second inter-byte timeout at 27 MHz */
#define RX_TIMEOUT_CYCLES CPU_CLK_HZ

#define RSP_PREAMBLE 0xA5U
#define RSP_OK       'K'
#define RSP_ERR_LEN  'L'
#define RSP_ERR_CRC  'C'
#define RSP_ERR_TO   'T'

static uint32_t crc32_update(uint32_t crc, uint8_t b)
{
    crc ^= (uint32_t)b;
    for (int i = 0; i < 8; i++) {
        if (crc & 1U) {
            crc = (crc >> 1) ^ 0xEDB88320UL;
        } else {
            crc >>= 1;
        }
    }
    return crc;
}

static int uart_getc_timeout(uint8_t* out)
{
    uint32_t start = TIMER_CYCLES;
    while (!uart_rx_ready()) {
        if ((uint32_t)(TIMER_CYCLES - start) >= RX_TIMEOUT_CYCLES) {
            return -1;
        }
    }
    *out = (uint8_t)(UART_RX_DATA & 0xFFU);
    return 0;
}

static void uart_tx_flush(void)
{
    while (UART_TX_BUSY & 1U) {
        /* wait for last byte to finish shifting out */
    }
}

static void send_reply(uint8_t status)
{
    uart_putc((char)RSP_PREAMBLE);
    uart_putc((char)status);
    uart_tx_flush();
}

static void wait_for_magic(void)
{
    static const uint8_t magic[4] = { 'R', 'V', 'B', 'L' };
    uint32_t matched = 0;

    while (matched < 4U) {
        uint8_t b = (uint8_t)uart_getc();
        if (b == magic[matched]) {
            matched++;
        } else if (b == magic[0]) {
            matched = 1U;
        } else {
            matched = 0U;
        }
    }
}

static void __attribute__((noreturn)) jump_to_app(void)
{
    led_write(0x00U);
    /* Inline asm avoids C UB from calling a NULL (0x0000_0000) function pointer */
    __asm__ volatile("jr %0" : : "r"(IMEM_BASE));
    __builtin_unreachable();
}

int main(void)
{
    uint32_t magic_seen = BOOT_STATUS & 1U;

    /* On normal power-on / reset, auto-boot preloaded IMEM image if present */
    if (!magic_seen) {
        uint32_t first_word = *(volatile uint32_t*)IMEM_BASE;
        if (first_word != NOP_INST && first_word != 0x00000000UL) {
            jump_to_app();
        }
    }

    for (;;) {
        if (!magic_seen) {
            wait_for_magic();
        }
        magic_seen = 0U;

        uint32_t crc = 0xFFFFFFFFUL;
        uint32_t length = 0U;
        int timed_out = 0;

        /* Receive 4-byte little-endian payload length */
        for (uint32_t i = 0; i < 4U; i++) {
            uint8_t b = 0;
            if (uart_getc_timeout(&b) < 0) {
                timed_out = 1;
                break;
            }
            length |= ((uint32_t)b) << (i * 8U);
            crc = crc32_update(crc, b);
        }

        if (timed_out) {
            send_reply(RSP_ERR_TO);
            led_write(0x33U);
            continue;
        }

        if (length == 0U || length > IMEM_MAX_BYTES) {
            send_reply(RSP_ERR_LEN);
            led_write(0x33U);
            continue;
        }

        /* Receive payload and write 32-bit words directly into IMEM */
        volatile uint32_t* imem = (volatile uint32_t*)IMEM_BASE;
        uint32_t word_idx = 0U;
        uint32_t word_buf = 0U;
        uint32_t lane = 0U;

        for (uint32_t i = 0; i < length; i++) {
            uint8_t b = 0;
            if (uart_getc_timeout(&b) < 0) {
                timed_out = 1;
                break;
            }
            crc = crc32_update(crc, b);
            word_buf |= ((uint32_t)b) << (lane * 8U);
            lane++;

            if (lane == 4U || (i + 1U) == length) {
                imem[word_idx++] = word_buf;
                word_buf = 0U;
                lane = 0U;
            }

            led_write(0x20U | ((i >> 5) & 0x1FU));
        }

        if (timed_out) {
            send_reply(RSP_ERR_TO);
            led_write(0x33U);
            continue;
        }

        /* Receive 4-byte little-endian IEEE 802.3 CRC-32 */
        uint32_t rx_crc = 0U;
        for (uint32_t i = 0; i < 4U; i++) {
            uint8_t b = 0;
            if (uart_getc_timeout(&b) < 0) {
                timed_out = 1;
                break;
            }
            rx_crc |= ((uint32_t)b) << (i * 8U);
        }

        if (timed_out) {
            send_reply(RSP_ERR_TO);
            led_write(0x33U);
            continue;
        }

        if ((~crc) != rx_crc) {
            send_reply(RSP_ERR_CRC);
            led_write(0x33U);
            continue;
        }

        send_reply(RSP_OK);
        jump_to_app();
    }
}
