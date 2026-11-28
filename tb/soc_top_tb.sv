module soc_top_tb;

    localparam int CLK_FREQ     = 27_000_000;
    localparam int BAUD_RATE    = 115_200;
    localparam int CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;  // 234 cycles/bit

    logic       clk_27m;
    logic       btn_s1;
    logic       uart_rx;
    logic       uart_tx;
    logic [5:0] led;
`ifdef RUN_ALL_TB
    logic       tb_done = 1'b0;
`endif

    soc_top #(
        .HEX_FILE           (""),
        .CLK_FREQ           (CLK_FREQ),
        .BAUD_RATE          (BAUD_RATE),
        .IMEM_WORDS         (256),
        .DMEM_WORDS         (256),
        .BOOT_TIMEOUT_CYCLES(CLKS_PER_BIT * 50)
    ) dut (
        .clk_27m(clk_27m),
        .btn_s1 (btn_s1),
        .uart_rx(uart_rx),
        .uart_tx(uart_tx),
        .led    (led)
    );

    initial begin
        clk_27m = 1'b0;
        forever #5 clk_27m = ~clk_27m;
    end

    // Drive one 8N1 UART frame into soc_top uart_rx
    task automatic send_uart_byte(input logic [7:0] b);
        uart_rx = 1'b0;  // start bit
        repeat (CLKS_PER_BIT) @(posedge clk_27m);

        for (int i = 0; i < 8; i++) begin
            uart_rx = b[i];
            repeat (CLKS_PER_BIT) @(posedge clk_27m);
        end

        uart_rx = 1'b1;  // stop bit
        repeat (CLKS_PER_BIT) @(posedge clk_27m);
    endtask

    // Receive one 8N1 UART frame from soc_top uart_tx
    task automatic recv_uart_byte(output logic [7:0] rx);
        wait (uart_tx === 1'b0);
        repeat (CLKS_PER_BIT / 2) @(posedge clk_27m);
        assert (uart_tx === 1'b0)
        else $fatal(1, "FAIL [soc_top]: UART start bit framing error");

        for (int i = 0; i < 8; i++) begin
            repeat (CLKS_PER_BIT) @(posedge clk_27m);
            rx[i] = uart_tx;
        end

        repeat (CLKS_PER_BIT) @(posedge clk_27m);
        assert (uart_tx === 1'b1)
        else $fatal(1, "FAIL [soc_top]: UART stop bit framing error");
    endtask

    function automatic logic [31:0] crc32_step(input logic [31:0] c_in, input logic [7:0] b);
        logic [31:0] c;
        c = c_in ^ {24'd0, b};
        for (int i = 0; i < 8; i++) begin
            c = c[0] ? ((c >> 1) ^ 32'hEDB8_8320) : (c >> 1);
        end
        return c;
    endfunction

    // Upload a 32-bit word image over the serial uart_rx pin using the RVBL protocol
    task automatic bootload_words(input logic [31:0] words[], input int num_words);
        logic [31:0] crc;
        logic [31:0] byte_len;
        logic [31:0] final_crc;

        byte_len = 32'(num_words * 4);
        crc      = 32'hFFFF_FFFF;

        send_uart_byte("R");
        send_uart_byte("V");
        send_uart_byte("B");
        send_uart_byte("L");

        for (int i = 0; i < 4; i++) begin
            logic [7:0] lb;
            lb  = byte_len[i*8 +: 8];
            crc = crc32_step(crc, lb);
            send_uart_byte(lb);
        end

        for (int w = 0; w < num_words; w++) begin
            for (int b = 0; b < 4; b++) begin
                logic [7:0] db;
                db  = words[w][b*8 +: 8];
                crc = crc32_step(crc, db);
                send_uart_byte(db);
            end
        end

        final_crc = ~crc;
        for (int i = 0; i < 4; i++) begin
            send_uart_byte(final_crc[i*8 +: 8]);
        end
    endtask

    initial begin
        logic [ 7:0] rx_buf[4];
        logic [ 7:0] exp_buf[4];
        logic [ 7:0] rsp_pre, rsp_code;
        logic [ 7:0] rx_buf2[4];
        logic [ 7:0] exp_buf2[4];
        logic [31:0] boot_prog[];

`ifndef RUN_ALL_TB
        $dumpfile("soc_top_tb.vcd");
        $dumpvars(0, soc_top_tb);
`endif

        uart_rx = 1'b1;  // UART RX idle high

        exp_buf[0] = "H";
        exp_buf[1] = "I";
        exp_buf[2] = "!";
        exp_buf[3] = "\n";

        // =====================================================================
        // Phase 1: Initial ROM image execution (pre-loaded in IMEM)
        //   1. Store/load DMEM[0] = 0x15, write to GPIO LEDs (active-low -> ~0x15)
        //   2. Read hardware cycle timer (0x1000_000C) into DMEM[1]
        //   3. Read "HI!\n" from IMEM .rodata (0x80) and stream via UART TX MMIO
        //   4. Wait for UART idle, update GPIO LEDs to 0x2A, read back to DMEM[2], halt
        // =====================================================================
        dut.u_imem.mem[0]  = 32'h0001_00B7;  // 0x00: lui  x1, 0x00010    (DMEM base)
        dut.u_imem.mem[1]  = 32'h1000_0137;  // 0x04: lui  x2, 0x10000    (MMIO base)
        dut.u_imem.mem[2]  = 32'h0150_0193;  // 0x08: addi x3, x0, 0x15
        dut.u_imem.mem[3]  = 32'h0030_A023;  // 0x0C: sw   x3, 0(x1)      (DMEM[0] = 0x15)
        dut.u_imem.mem[4]  = 32'h0000_A203;  // 0x10: lw   x4, 0(x1)      (x4 = DMEM[0])
        dut.u_imem.mem[5]  = 32'h0041_2423;  // 0x14: sw   x4, 8(x2)      (GPIO_LED = 0x15)
        dut.u_imem.mem[6]  = 32'h00C1_2383;  // 0x18: lw   x7, 12(x2)     (x7 = TIMER)
        dut.u_imem.mem[7]  = 32'h0070_A223;  // 0x1C: sw   x7, 4(x1)      (DMEM[1] = TIMER)
        dut.u_imem.mem[8]  = 32'h0800_0293;  // 0x20: addi x5, x0, 0x80   (str ptr in ROM)
        dut.u_imem.mem[9]  = 32'h0002_C303;  // 0x24: lbu  x6, 0(x5)      (loop: c = *str)
        dut.u_imem.mem[10] = 32'h0003_0C63;  // 0x28: beq  x6, x0, +24    (-> 0x40)
        dut.u_imem.mem[11] = 32'h0041_2183;  // 0x2C: lw   x3, 4(x2)      (wait_tx: UART_BUSY)
        dut.u_imem.mem[12] = 32'hFE01_9EE3;  // 0x30: bne  x3, x0, -4     (-> 0x2C)
        dut.u_imem.mem[13] = 32'h0061_2023;  // 0x34: sw   x6, 0(x2)      (UART_DATA = c)
        dut.u_imem.mem[14] = 32'h0012_8293;  // 0x38: addi x5, x5, 1      (str++)
        dut.u_imem.mem[15] = 32'hFE9F_F06F;  // 0x3C: jal  x0, -24        (-> 0x24)
        dut.u_imem.mem[16] = 32'h0041_2183;  // 0x40: lw   x3, 4(x2)      (wait_done: UART_BUSY)
        dut.u_imem.mem[17] = 32'hFE01_9EE3;  // 0x44: bne  x3, x0, -4     (-> 0x40)
        dut.u_imem.mem[18] = 32'h02A0_0193;  // 0x48: addi x3, x0, 0x2A
        dut.u_imem.mem[19] = 32'h0031_2423;  // 0x4C: sw   x3, 8(x2)      (GPIO_LED = 0x2A)
        dut.u_imem.mem[20] = 32'h0081_2403;  // 0x50: lw   x8, 8(x2)      (read back GPIO_LED)
        dut.u_imem.mem[21] = 32'h0080_A423;  // 0x54: sw   x8, 8(x1)      (DMEM[2] = 0x2A)
        dut.u_imem.mem[22] = 32'h0000_006F;  // 0x58: jal  x0, 0          (halt)

        // .rodata string "HI!\n\0" at 0x0000_0080
        dut.u_imem.mem[32] = 32'h0A21_4948;
        dut.u_imem.mem[33] = 32'h0000_0000;

        // Assert reset button S1 (active-high), then release
        btn_s1 = 1'b1;
        repeat (3) @(posedge clk_27m);
        #1;
        assert (led === 6'b111111 && uart_tx === 1'b1)
        else $fatal(1, "FAIL [soc_top]: Bad reset outputs (led=%b uart_tx=%b)", led, uart_tx);

        @(negedge clk_27m);
        btn_s1 = 1'b0;

        // Capture the 4 UART bytes transmitted by the CPU (with timeout watchdog)
        fork
            begin
                wait (led === ~6'h15);
                for (int i = 0; i < 4; i++) begin
                    recv_uart_byte(rx_buf[i]);
                end
                wait (led === ~6'h2A);
                repeat (10) @(posedge clk_27m);
            end
            begin
                repeat (CLKS_PER_BIT * 60) @(posedge clk_27m);
                $fatal(1, "FAIL [soc_top]: Timeout waiting for Phase 1 UART/GPIO completion");
            end
        join_any
        disable fork;

        for (int i = 0; i < 4; i++) begin
            assert (rx_buf[i] === exp_buf[i])
            else
                $fatal(
                    1,
                    "FAIL [soc_top]: Phase 1 UART byte[%0d] got 0x%02h, expected 0x%02h",
                    i,
                    rx_buf[i],
                    exp_buf[i]
                );
        end

        assert ({dut.u_dmem.mem3[0], dut.u_dmem.mem2[0], dut.u_dmem.mem1[0], dut.u_dmem.mem0[0]} === 32'h0000_0015)
        else $fatal(1, "FAIL [soc_top]: DMEM[0] mismatch");

        assert ({dut.u_dmem.mem3[1], dut.u_dmem.mem2[1], dut.u_dmem.mem1[1], dut.u_dmem.mem0[1]} > 32'd0)
        else $fatal(1, "FAIL [soc_top]: Timer value stored in DMEM[1] was 0");

        assert ({dut.u_dmem.mem3[2], dut.u_dmem.mem2[2], dut.u_dmem.mem1[2], dut.u_dmem.mem0[2]} === 32'h0000_002A)
        else $fatal(1, "FAIL [soc_top]: GPIO readback stored in DMEM[2] mismatch");

        // =====================================================================
        // Phase 2: Over-UART Bootload of a brand-new RV32I binary
        //   Streams a 72-byte (18-word) program via uart_rx without pressing btn_s1:
        //   1. Sets GPIO_LED = 0x33
        //   2. Prints "OK!\n" from .rodata at 0x40 over UART TX
        //   3. Writes 0x0000_05A5 to DMEM[0] and halts
        // =====================================================================
        boot_prog = '{
            32'h0001_00B7,  // 0x00: lui  x1, 0x00010    (DMEM base)
            32'h1000_0137,  // 0x04: lui  x2, 0x10000    (MMIO base)
            32'h0330_0193,  // 0x08: addi x3, x0, 0x33
            32'h0031_2423,  // 0x0C: sw   x3, 8(x2)      (GPIO_LED = 0x33)
            32'h0400_0293,  // 0x10: addi x5, x0, 0x40   (str ptr in ROM)
            32'h0002_C303,  // 0x14: lbu  x6, 0(x5)      (loop: c = *str)
            32'h0003_0C63,  // 0x18: beq  x6, x0, +24    (-> 0x30)
            32'h0041_2183,  // 0x1C: lw   x3, 4(x2)      (wait_tx: UART_BUSY)
            32'hFE01_9EE3,  // 0x20: bne  x3, x0, -4     (-> 0x1C)
            32'h0061_2023,  // 0x24: sw   x6, 0(x2)      (UART_DATA = c)
            32'h0012_8293,  // 0x28: addi x5, x5, 1      (str++)
            32'hFE9F_F06F,  // 0x2C: jal  x0, -24        (-> 0x14)
            32'h5A50_0193,  // 0x30: addi x3, x0, 0x5A5
            32'h0030_A023,  // 0x34: sw   x3, 0(x1)      (DMEM[0] = 0x5A5)
            32'h0000_006F,  // 0x38: jal  x0, 0          (halt)
            32'h0000_0013,  // 0x3C: nop
            32'h0A21_4B4F,  // 0x40: "OK!\n"
            32'h0000_0000   // 0x44: "\0"
        };

        exp_buf2[0] = "O";
        exp_buf2[1] = "K";
        exp_buf2[2] = "!";
        exp_buf2[3] = "\n";

        fork
            begin
                // Stream the full RVBL packet over uart_rx
                bootload_words(boot_prog, boot_prog.size());
                // Receive bootloader 2-byte ACK [0xA5, 'K']
                recv_uart_byte(rsp_pre);
                recv_uart_byte(rsp_code);
                // Receive "OK!\n" printed by the newly bootloaded program
                for (int i = 0; i < 4; i++) begin
                    recv_uart_byte(rx_buf2[i]);
                end
                repeat (20) @(posedge clk_27m);
            end
            begin
                repeat (CLKS_PER_BIT * 1200) @(posedge clk_27m);
                $fatal(1, "FAIL [soc_top]: Timeout waiting for Phase 2 UART bootload + execution");
            end
        join_any
        disable fork;

        assert (rsp_pre === 8'hA5 && rsp_code === "K")
        else $fatal(1, "FAIL [soc_top]: Bootloader reply got [0x%02h, 0x%02h], expected [0xA5, 'K']",
                    rsp_pre, rsp_code);

        for (int i = 0; i < 4; i++) begin
            assert (rx_buf2[i] === exp_buf2[i])
            else
                $fatal(
                    1,
                    "FAIL [soc_top]: Phase 2 UART byte[%0d] got 0x%02h, expected 0x%02h",
                    i,
                    rx_buf2[i],
                    exp_buf2[i]
                );
        end

        assert (led === ~6'h33)
        else $fatal(1, "FAIL [soc_top]: Phase 2 LED mismatch (got %b, expected %b)", led, ~6'h33);

        assert ({dut.u_dmem.mem3[0], dut.u_dmem.mem2[0], dut.u_dmem.mem1[0], dut.u_dmem.mem0[0]} === 32'h0000_05A5)
        else $fatal(1, "FAIL [soc_top]: Phase 2 DMEM[0] mismatch");

        $display("PASS: All soc_top tests passed (including end-to-end UART bootload).");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule
