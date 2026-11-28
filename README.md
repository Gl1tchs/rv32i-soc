# rv32im implementation in system-verilog

A weekend project I have worked on to understand computer architecture in a deeper level.

---

It is a single pipeline RISCV32IM instruction set decoder, executor with custom vector operations (because why not).

Also check out sw/zig and sw/rust branches! I was interesed in running other languages on the CPU so implemented the same software in zig and rust.

## Building

I have tested the code on tangnano20k FPGA which has 64MB SDRAM and 20K LUTs.

```bash
# Building
make # :)
# Flashing FPGA bitstream (only needed once or when RTL changes)
make flash
# Rebuild firmware and upload .bin over UART without resynthesizing!
make load
# Upload and immediately attach to UART output
make load MONITOR=1
# Or upload any .bin directly (e.g. from C, Zig, or Rust)
python3 scripts/uart_load.py path/to/program.bin --port /dev/cu.usbserial-... --monitor
# Also
make sw # to rebuild firmware
```

## UART Bootloader

The SoC includes a 2 KB C Boot ROM (`sw/bootrom/main.c` baked into `rtl/bootrom.sv` at `0x0002_0000`) with a tiny hardware `"RVBL"` reset trigger in `rtl/soc_top.sv` wired to the Tang Nano 20K on-board USB-UART (TX pin 69, RX pin 70, 115200 8N1). You can upload any flat `.bin` image (up to 16 KB) at any time without resynthesizing or pressing reset:

- **Host -> FPGA**: `"RVBL"` (4B magic) + `length` (4B LE) + `payload` (`length` bytes) + `CRC-32` (4B LE, IEEE 802.3 over `length || payload`)
- **FPGA -> Host**: `0xA5` + status byte (`'K'` OK & rebooted, `'L'` length error, `'C'` CRC mismatch, `'T'` timeout)

## Roadmap

I will try to implement some more features in the future when I have time to do so such as:

- [x] mul / mulh extension
- [x] div / rem extension and complete rv32m implementation
- [x] Simple bootloader over UART so that I don't have to resynthetize the code and flash again
- [ ] Vector registry: Vector registry file on distributed shadow sram
