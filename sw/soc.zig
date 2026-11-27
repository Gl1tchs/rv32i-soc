pub const cpu_clk_hz: u32 = 27_000_000;

const uart_tx_data: *volatile u32 = @ptrFromInt(0x1000_0000);
const uart_tx_busy: *volatile u32 = @ptrFromInt(0x1000_0004);
const gpio_led: *volatile u32 = @ptrFromInt(0x1000_0008);
const timer_cycles_reg: *volatile u32 = @ptrFromInt(0x1000_000C);

pub inline fn ledWrite(mask: u32) void {
    gpio_led.* = mask & 0x3F;
}

pub inline fn timerCycles() u32 {
    return timer_cycles_reg.*;
}

pub inline fn delayCycles(cycles: u32) void {
    const start = timerCycles();
    while (timerCycles() -% start < cycles) {}
}

pub inline fn uartPutc(c: u8) void {
    while ((uart_tx_busy.* & 1) != 0) {}
    uart_tx_data.* = c;
}

pub fn uartPuts(s: []const u8) void {
    for (s) |c| {
        uartPutc(c);
    }
}

/// Print unsigned decimal without hardware divide (pure RV32I).
pub fn uartPutUint(val: u32) void {
    const pow10 = [10]u32{
        1_000_000_000, 100_000_000, 10_000_000, 1_000_000, 100_000,
        10_000,        1_000,       100,        10,        1,
    };
    var v = val;
    var started = false;
    for (pow10, 0..) |p, i| {
        var d: u8 = 0;
        while (v >= p) {
            v -= p;
            d += 1;
        }
        if (d != 0 or started or i == 9) {
            uartPutc('0' + d);
            started = true;
        }
    }
}

pub fn uartPutInt(val: i32) void {
    if (val < 0) {
        uartPutc('-');
        uartPutUint(0 -% @as(u32, @bitCast(val)));
    } else {
        uartPutUint(@intCast(val));
    }
}

pub const Vec4i8 = [4]i8;
pub const Vec4u8 = [4]u8;

pub inline fn vdot4(a: Vec4i8, b: Vec4i8) i32 {
    const raw_a: u32 = @bitCast(a);
    const raw_b: u32 = @bitCast(b);
    return asm volatile (".insn r 0x0B, 0b000, 0x00, %[rd], %[rs1], %[rs2]"
        : [rd] "=r" (-> i32),
        : [rs1] "r" (raw_a),
          [rs2] "r" (raw_b),
    );
}

pub inline fn vdot4u(a: Vec4u8, b: Vec4u8) u32 {
    const raw_a: u32 = @bitCast(a);
    const raw_b: u32 = @bitCast(b);
    return asm volatile (".insn r 0x0B, 0b001, 0x00, %[rd], %[rs1], %[rs2]"
        : [rd] "=r" (-> u32),
        : [rs1] "r" (raw_a),
          [rs2] "r" (raw_b),
    );
}

pub inline fn vadd4(a: Vec4i8, b: Vec4i8) Vec4i8 {
    const raw_a: u32 = @bitCast(a);
    const raw_b: u32 = @bitCast(b);
    const res = asm volatile (".insn r 0x0B, 0b010, 0x00, %[rd], %[rs1], %[rs2]"
        : [rd] "=r" (-> u32),
        : [rs1] "r" (raw_a),
          [rs2] "r" (raw_b),
    );
    return @bitCast(res);
}
