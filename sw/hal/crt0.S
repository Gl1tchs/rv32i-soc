    .section .text.start, "ax"
    .global _start
_start:
    /* Set up stack pointer at top of 16 KB DMEM */
    la   sp, _stack_top

    /* Copy initialized .data from ROM to RAM */
    la   t0, _data_load
    la   t1, _data_start
    la   t2, _data_end
1:
    bgeu t1, t2, 2f
    lw   t3, 0(t0)
    sw   t3, 0(t1)
    addi t0, t0, 4
    addi t1, t1, 4
    j    1b

    /* Zero-initialize .bss */
2:
    la   t0, _bss_start
    la   t1, _bss_end
3:
    bgeu t0, t1, 4f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    3b

    /* Enter C main */
4:
    call main

    /* Halt if main ever returns */
5:
    j    5b
