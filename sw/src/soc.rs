use core::arch::asm;
use core::ptr::{read_volatile, write_volatile};

pub const CPU_CLK_HZ: u32 = 27_000_000;

const UART_TX_DATA: *mut u32 = 0x1000_0000 as *mut u32;
const UART_TX_BUSY: *const u32 = 0x1000_0004 as *const u32;
const GPIO_LED: *mut u32 = 0x1000_0008 as *mut u32;
const TIMER_CYCLES: *const u32 = 0x1000_000C as *const u32;

#[inline(always)]
pub fn led_write(mask: u32) {
    unsafe { write_volatile(GPIO_LED, mask & 0x3F) };
}

#[inline(always)]
pub fn timer_cycles() -> u32 {
    unsafe { read_volatile(TIMER_CYCLES) }
}

#[inline(always)]
#[allow(dead_code)]
pub fn delay_cycles(cycles: u32) {
    let start = timer_cycles();
    while timer_cycles().wrapping_sub(start) < cycles {}
}

#[inline(always)]
pub fn uart_putc(c: u8) {
    while (unsafe { read_volatile(UART_TX_BUSY) } & 1) != 0 {}
    unsafe { write_volatile(UART_TX_DATA, c as u32) };
}

pub fn uart_puts(s: &str) {
    for &b in s.as_bytes() {
        uart_putc(b);
    }
}

/// Print unsigned decimal without hardware divide (pure RV32I).
pub fn uart_put_uint(mut v: u32) {
    const POW10: [u32; 10] = [
        1_000_000_000, 100_000_000, 10_000_000, 1_000_000, 100_000,
        10_000,        1_000,       100,        10,        1,
    ];
    let mut started = false;
    for (i, &p) in POW10.iter().enumerate() {
        let mut d: u8 = 0;
        while v >= p {
            v -= p;
            d += 1;
        }
        if d != 0 || started || i == 9 {
            uart_putc(b'0' + d);
            started = true;
        }
    }
}

pub fn uart_put_int(v: i32) {
    if v < 0 {
        uart_putc(b'-');
        uart_put_uint(0u32.wrapping_sub(v as u32));
    } else {
        uart_put_uint(v as u32);
    }
}

pub type Vec4i8 = [i8; 4];
pub type Vec4u8 = [u8; 4];

#[inline(always)]
pub fn vdot4(a: Vec4i8, b: Vec4i8) -> i32 {
    let raw_a = u32::from_ne_bytes(a.map(|x| x as u8));
    let raw_b = u32::from_ne_bytes(b.map(|x| x as u8));
    let res: i32;
    unsafe {
        asm!(
            ".insn r 0x0B, 0b000, 0x00, {rd}, {rs1}, {rs2}",
            rd = lateout(reg) res,
            rs1 = in(reg) raw_a,
            rs2 = in(reg) raw_b,
            options(nomem, nostack),
        );
    }
    res
}

#[inline(always)]
#[allow(dead_code)]
pub fn vdot4u(a: Vec4u8, b: Vec4u8) -> u32 {
    let raw_a = u32::from_ne_bytes(a);
    let raw_b = u32::from_ne_bytes(b);
    let res: u32;
    unsafe {
        asm!(
            ".insn r 0x0B, 0b001, 0x00, {rd}, {rs1}, {rs2}",
            rd = lateout(reg) res,
            rs1 = in(reg) raw_a,
            rs2 = in(reg) raw_b,
            options(nomem, nostack),
        );
    }
    res
}

#[inline(always)]
pub fn vadd4(a: Vec4i8, b: Vec4i8) -> Vec4i8 {
    let raw_a = u32::from_ne_bytes(a.map(|x| x as u8));
    let raw_b = u32::from_ne_bytes(b.map(|x| x as u8));
    let res: u32;
    unsafe {
        asm!(
            ".insn r 0x0B, 0b010, 0x00, {rd}, {rs1}, {rs2}",
            rd = lateout(reg) res,
            rs1 = in(reg) raw_a,
            rs2 = in(reg) raw_b,
            options(nomem, nostack),
        );
    }
    res.to_ne_bytes().map(|x| x as i8)
}
