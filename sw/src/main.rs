#![no_std]
#![no_main]

mod soc;

use core::panic::PanicInfo;

// Blink period: 5 seconds at 27 MHz (500 ms ON, 4500 ms OFF)
const BLINK_PERIOD_CYCLES: u32 = 5 * soc::CPU_CLK_HZ;
const BLINK_ON_CYCLES: u32 = soc::CPU_CLK_HZ / 2;

#[panic_handler]
fn panic(_info: &PanicInfo) -> ! {
    loop {}
}

#[unsafe(no_mangle)]
pub extern "C" fn main() -> ! {
    let mut count: u32 = 0;

    soc::led_write(0x00);
    soc::uart_puts("RV32I SoC ready (Tang Nano 20K, 27 MHz, 115200 8N1) [Rust]\r\n");

    let a: soc::Vec4i8 = [1, 2, 3, 4];
    let b: soc::Vec4i8 = [4, 3, 2, 1];

    loop {
        let period_start = soc::timer_cycles();

        // Turn on LED[0] and report blink over UART
        soc::led_write(0x01);
        soc::uart_puts("Blink #");
        soc::uart_put_uint(count);
        soc::uart_puts(" - LED ON\r\n");

        // Keep LED on for 500 ms
        while soc::timer_cycles().wrapping_sub(period_start) < BLINK_ON_CYCLES {}

        // Turn off LED[0] for the remainder of the 5-second period
        soc::led_write(0x00);

        while soc::timer_cycles().wrapping_sub(period_start) < BLINK_PERIOD_CYCLES {}

        soc::uart_puts("VDOT4: ");
        soc::uart_put_int(soc::vdot4(a, b));

        let sum = soc::vadd4(a, b);
        soc::uart_puts("\r\nVADD4: [");
        for (i, &lane) in sum.iter().enumerate() {
            soc::uart_put_int(lane as i32);
            if i < 3 {
                soc::uart_puts(", ");
            }
        }
        soc::uart_puts("]\r\n");

        count = count.wrapping_add(1);
    }
}
