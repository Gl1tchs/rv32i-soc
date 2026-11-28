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
# Flashing
make flash
# Also
make sw # to rebuild firmware
```

## Roadmap

I will try to implement some more features in the future when I have time to do so such as:

- [x] mul / mulh extension
- [x] div / rem extension and complete rv32m implementation
- [ ] Simple bootloader over UART so that I don't have to resynthetize the code and flash again
- [ ] Vector registry: Vector registry file on distributed shadow sram
