module cpu_core_tb;

    logic        clk;
    logic        rst_n;
`ifdef RUN_ALL_TB
    logic        tb_done = 1'b0;
`endif

    // IMEM bus
    logic [31:0] imem_addr;
    logic [31:0] imem_next_addr;
    logic [31:0] imem_rdata;

    // DMEM bus
    logic [31:0] dmem_addr;
    logic [31:0] dmem_wdata;
    logic [ 3:0] dmem_wstrb;
    logic        dmem_we;
    logic        dmem_re;
    logic [31:0] dmem_rdata;

    // Behavioral memories (64 words = 256 bytes each)
    logic [31:0] imem       [0:63];
    logic [31:0] dmem       [0:63];

    // Instantiate DUT
    cpu_core #(
        .RESET_ADDR(32'h0000_0000)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .imem_addr     (imem_addr),
        .imem_next_addr(imem_next_addr),
        .imem_rdata    (imem_rdata),
        .dmem_addr     (dmem_addr),
        .dmem_wdata    (dmem_wdata),
        .dmem_wstrb    (dmem_wstrb),
        .dmem_we       (dmem_we),
        .dmem_re       (dmem_re),
        .dmem_rdata    (dmem_rdata)
    );

    // 10 ns period clock (100 MHz)
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // Asynchronous IMEM & DMEM reads (single-cycle model)
    assign imem_rdata = imem[imem_addr[7:2]];
    assign dmem_rdata = dmem[dmem_addr[7:2]];

    // Synchronous byte-strobed DMEM writes
    always_ff @(posedge clk) begin
        if (dmem_we) begin
            if (dmem_wstrb[0]) dmem[dmem_addr[7:2]][7:0] <= dmem_wdata[7:0];
            if (dmem_wstrb[1]) dmem[dmem_addr[7:2]][15:8] <= dmem_wdata[15:8];
            if (dmem_wstrb[2]) dmem[dmem_addr[7:2]][23:16] <= dmem_wdata[23:16];
            if (dmem_wstrb[3]) dmem[dmem_addr[7:2]][31:24] <= dmem_wdata[31:24];
        end
    end

    // Silence unused-signal lint warnings in behavioral model
    logic _unused_sigs;
    assign _unused_sigs = &{1'b0, dmem_re, imem_next_addr, dmem_addr[31:8], dmem_addr[1:0]};

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("cpu_core_tb.vcd");
        $dumpvars(0, cpu_core_tb);
`endif

        // Zero-initialize memories
        for (int i = 0; i < 64; i++) begin
            imem[i] = 32'h0000_0013;  // NOP (addi x0, x0, 0)
            dmem[i] = 32'h0000_0000;
        end

        // Load RV32I machine program
        imem[0] = 32'h0000_0093;  // 0x00: addi x1, x0, 0
        imem[1] = 32'h0010_0113;  // 0x04: addi x2, x0, 1
        imem[2] = 32'h00B0_0193;  // 0x08: addi x3, x0, 11
        imem[3] = 32'h0020_80B3;  // 0x0C: add  x1, x1, x2
        imem[4] = 32'h0011_0113;  // 0x10: addi x2, x2, 1
        imem[5] = 32'hFE31_1CE3;  // 0x14: bne  x2, x3, -8  (branch back to 0x0C)
        imem[6] = 32'h0001_0237;  // 0x18: lui  x4, 0x10    (x4 = 0x00010000)
        imem[7] = 32'h0012_2023;  // 0x1C: sw   x1, 0(x4)   (DMEM[0] = 55)
        imem[8] = 32'h0002_2283;  // 0x20: lw   x5, 0(x4)   (x5 = 55)
        imem[9] = 32'hFFB0_0313;  // 0x24: addi x6, x0, -5  (x6 = 0xFFFFFFFB)
        imem[10] = 32'h0062_0223;  // 0x28: sb   x6, 4(x4)   (DMEM[1][7:0] = 0xFB)
        imem[11] = 32'h0042_4383;  // 0x2C: lbu  x7, 4(x4)   (x7 = 0x000000FB)
        imem[12] = 32'h0080_046F;  // 0x30: jal  x8, +8      (x8 = 0x34, PC -> 0x38)
        imem[13] = 32'h0630_0293;  // 0x34: addi x5, x0, 99  (MUST BE SKIPPED)
        imem[14] = 32'h0072_2423;  // 0x38: sw   x7, 8(x4)   (DMEM[2] = 251)
        imem[15] = 32'h0000_006F;  // 0x3C: jal  x0, 0       (halt self-loop)

        // Hold reset low for 2 cycles, then release cleanly on negedge
        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        // Run 60 clock cycles (loop takes 3 + 10*3 + 10 = 43 cycles)
        repeat (60) @(posedge clk);
        #1;

        // Verify program reached halt loop at PC = 0x3C
        assert (imem_addr === 32'h0000_003C)
        else $fatal(1, "FAIL: Expected PC at halt (0x3C), got 0x%08h", imem_addr);

        // Verify loop sum 1..10 = 55 stored in DMEM[0]
        assert (dmem[0] === 32'd55)
        else $fatal(1, "FAIL: DMEM[0] expected 55, got %0d", dmem[0]);

        // Verify sb + lbu zero-extension = 251 stored in DMEM[2]
        assert (dmem[2] === 32'd251)
        else $fatal(1, "FAIL: DMEM[2] expected 251, got %0d", dmem[2]);

        // Verify jal skipped 0x34 (x5 stayed 55, not 99) and saved link address 0x34 in x8
        assert (dut.u_regfile.regs[5] === 32'd55)
        else
            $fatal(
                1, "FAIL: x5 expected 55 (jal failed to skip 0x34), got %0d", dut.u_regfile.regs[5]
            );

        assert (dut.u_regfile.regs[8] === 32'h0000_0034)
        else $fatal(1, "FAIL: x8 (link addr) expected 0x34, got 0x%08h", dut.u_regfile.regs[8]);

        $display("PASS: cpu_core executed RV32I loop, load/store, and jump tests!");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule

