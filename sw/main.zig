const soc = @import("soc.zig");

// Blink period: 5 seconds at 27 MHz (500 ms ON, 4500 ms OFF)
const blink_period_cycles: u32 = 5 * soc.cpu_clk_hz;
const blink_on_cycles: u32 = soc.cpu_clk_hz / 2;

export fn main() callconv(.c) noreturn {
    var count: u32 = 0;

    soc.ledWrite(0x00);
    soc.uartPuts("RV32I SoC ready (Tang Nano 20K, 27 MHz, 115200 8N1) [Zig]\r\n");

    const a: soc.Vec4i8 = .{ 1, 2, 3, 4 };
    const b: soc.Vec4i8 = .{ 4, 3, 2, 1 };

    while (true) {
        const period_start = soc.timerCycles();

        // Turn on LED[0] and report blink over UART
        soc.ledWrite(0x01);
        soc.uartPuts("Blink #");
        soc.uartPutUint(count);
        soc.uartPuts(" - LED ON\r\n");

        // Keep LED on for 500 ms
        while (soc.timerCycles() -% period_start < blink_on_cycles) {}

        // Turn off LED[0] for the remainder of the 5-second period
        soc.ledWrite(0x00);

        while (soc.timerCycles() -% period_start < blink_period_cycles) {}

        soc.uartPuts("VDOT4: ");
        soc.uartPutInt(soc.vdot4(a, b));

        const sum = soc.vadd4(a, b);
        soc.uartPuts("\r\nVADD4: [");
        for (sum, 0..) |lane, i| {
            soc.uartPutInt(lane);
            if (i < 3) soc.uartPuts(", ");
        }
        soc.uartPuts("]\r\n");

        count +%= 1;
    }
}
