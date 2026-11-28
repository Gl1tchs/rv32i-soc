module div_unit_tb;
    import cpu_pkg::*;

    logic        clk;
    logic        rst_n;
    logic        start;
    logic        is_signed;
    logic        is_rem;
    logic [31:0] a;
    logic [31:0] b;
    logic [31:0] result;
    logic        stall;
`ifdef RUN_ALL_TB
    logic        tb_done = 1'b0;
`endif

    div_unit dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .is_signed(is_signed),
        .is_rem   (is_rem),
        .a        (a),
        .b        (b),
        .result   (result),
        .stall    (stall)
    );

    // 27 MHz clock (~37 ns period)
    initial clk = 1'b0;
    always #18.5 clk = ~clk;

    task automatic run_div_check(input string name, input logic t_signed, input logic t_rem,
                                 input logic [31:0] t_a, input logic [31:0] t_b,
                                 input logic [31:0] expected, input int expected_stall_cycles);
        int stall_cycles;
        begin
            // Drive inputs just after posedge (mimics instruction decode settling)
            @(posedge clk);
            #1;
            start        = 1'b1;
            is_signed    = t_signed;
            is_rem       = t_rem;
            a            = t_a;
            b            = t_b;

            // Count cycles while stall remains asserted
            stall_cycles = 0;
            #1;
            while (stall === 1'b1) begin
                stall_cycles++;
                if (stall_cycles > 40) begin
                    $fatal(1, "FAIL [div_unit/%s]: Timeout (stalled > 40 cycles)", name);
                end
                @(posedge clk);
                #1;
            end

            // At this point stall == 0 (DONE cycle): cpu_core latches result on the next posedge
            assert (result === expected)
            else
                $fatal(
                    1,
                    "FAIL [div_unit/%s]: got 0x%08h (%0d), expected 0x%08h (%0d)",
                    name,
                    result,
                    $signed(result),
                    expected,
                    $signed(expected)
                );

            assert (stall_cycles === expected_stall_cycles)
            else
                $fatal(
                    1,
                    "FAIL [div_unit/%s]: took %0d stall cycles, expected %0d",
                    name,
                    stall_cycles,
                    expected_stall_cycles
                );

            // Advance past DONE posedge so FSM returns to IDLE
            @(posedge clk);
            #1;
            start = 1'b0;
        end
    endtask

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("div_unit_tb.vcd");
        $dumpvars(0, div_unit_tb);
`endif

        rst_n     = 1'b0;
        start     = 1'b0;
        is_signed = 1'b0;
        is_rem    = 1'b0;
        a         = 32'd0;
        b         = 32'd0;

        repeat (3) @(posedge clk);
        #1;
        rst_n = 1'b1;

        run_div_check("DIV  100 / 7", 1'b1, 1'b0, 32'sd100, 32'sd7, 32'sd14, 33);
        run_div_check("DIV -100 / 7", 1'b1, 1'b0, -32'sd100, 32'sd7, -32'sd14, 33);
        run_div_check("DIV  100 / -7", 1'b1, 1'b0, 32'sd100, -32'sd7, -32'sd14, 33);
        run_div_check("DIV -100 / -7", 1'b1, 1'b0, -32'sd100, -32'sd7, 32'sd14, 33);
        run_div_check("DIV  0 / -99", 1'b1, 1'b0, 32'sd0, -32'sd99, 32'sd0, 33);
        run_div_check("DIV  INT32_MIN / 2", 1'b1, 1'b0, 32'h8000_0000, 32'sd2, 32'hC000_0000, 33);

        run_div_check("REM  100 % 7", 1'b1, 1'b1, 32'sd100, 32'sd7, 32'sd2, 33);
        run_div_check("REM -100 % 7", 1'b1, 1'b1, -32'sd100, 32'sd7, -32'sd2, 33);
        run_div_check("REM  100 % -7", 1'b1, 1'b1, 32'sd100, -32'sd7, 32'sd2, 33);
        run_div_check("REM -100 % -7", 1'b1, 1'b1, -32'sd100, -32'sd7, -32'sd2, 33);

        // 0x8000_0005 (2,147,483,653) / 10 = 214,748,365 (0x0CCC_CCCD), rem = 3
        run_div_check("DIVU 0x80000005 / 10", 1'b0, 1'b0, 32'h8000_0005, 32'd10, 32'd214748365, 33);
        run_div_check("REMU 0x80000005 % 10", 1'b0, 1'b1, 32'h8000_0005, 32'd10, 32'd3, 33);
        run_div_check("DIVU UINT32_MAX / 2", 1'b0, 1'b0, 32'hFFFF_FFFF, 32'd2, 32'h7FFF_FFFF, 33);
        run_div_check("REMU UINT32_MAX % 2", 1'b0, 1'b1, 32'hFFFF_FFFF, 32'd2, 32'd1, 33);

        // Divide by zero: quot = -1 (0xFFFF_FFFF), rem = dividend (a)
        run_div_check("DIV  by zero", 1'b1, 1'b0, 32'sd42, 32'sd0, 32'hFFFF_FFFF, 1);
        run_div_check("DIVU by zero", 1'b0, 1'b0, 32'h1234_5678, 32'd0, 32'hFFFF_FFFF, 1);
        run_div_check("REM  by zero", 1'b1, 1'b1, -32'sd42, 32'sd0, -32'sd42, 1);
        run_div_check("REMU by zero", 1'b0, 1'b1, 32'hDEAD_BEEF, 32'd0, 32'hDEAD_BEEF, 1);

        // Signed overflow: INT32_MIN / -1 -> quot = INT32_MIN (0x8000_0000), rem = 0
        run_div_check("DIV  INT32_MIN / -1", 1'b1, 1'b0, 32'h8000_0000, 32'hFFFF_FFFF,
                      32'h8000_0000, 1);
        run_div_check("REM  INT32_MIN % -1", 1'b1, 1'b1, 32'h8000_0000, 32'hFFFF_FFFF, 32'd0, 1);

        // Unsigned 0x8000_0000 / 0xFFFF_FFFF must NOT trigger signed overflow (quot = 0, rem = 0x8000_0000)
        run_div_check("DIVU 0x80000000 / -1", 1'b0, 1'b0, 32'h8000_0000, 32'hFFFF_FFFF, 32'd0, 33);
        run_div_check("REMU 0x80000000 % -1", 1'b0, 1'b1, 32'h8000_0000, 32'hFFFF_FFFF,
                      32'h8000_0000, 33);

        // Back-to-back DIVU -> REMU with start held continuously high across DONE -> IDLE
        begin
            int b2b_stalls;

            @(posedge clk);
            #1;
            start     = 1'b1;
            is_signed = 1'b0;
            is_rem    = 1'b0;
            a         = 32'd133;
            b         = 32'd100;

            b2b_stalls = 0;
            #1;
            while (stall === 1'b1) begin
                b2b_stalls++;
                if (b2b_stalls > 40) $fatal(1, "FAIL [div_unit/B2B DIVU]: Timeout");
                @(posedge clk);
                #1;
            end
            assert (result === 32'd1 && b2b_stalls === 33)
            else $fatal(1, "FAIL [div_unit/B2B DIVU]: got %0d (%0d stalls)", result, b2b_stalls);

            // Next posedge finishes DIVU (DONE -> IDLE); keep start=1 and switch directly to REMU
            @(posedge clk);
            #1;
            is_rem = 1'b1;

            b2b_stalls = 0;
            #1;
            while (stall === 1'b1) begin
                b2b_stalls++;
                if (b2b_stalls > 40) $fatal(1, "FAIL [div_unit/B2B REMU]: Timeout");
                @(posedge clk);
                #1;
            end
            assert (result === 32'd33 && b2b_stalls === 33)
            else $fatal(1, "FAIL [div_unit/B2B REMU]: got %0d (%0d stalls)", result, b2b_stalls);

            @(posedge clk);
            #1;
            start = 1'b0;
        end

        $display("PASS: All div_unit tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule

