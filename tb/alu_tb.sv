module alu_tb;
    import cpu_pkg::*;

    logic [31:0] a, b, result;
    alu_op_e op;
    logic zero;
`ifdef RUN_ALL_TB
    logic tb_done = 1'b0;
`endif

    // instantiate the device under test
    alu dut (.*);  // same as writing .op = op, .a = a ...

    task automatic check(input alu_op_e t_op, input logic [31:0] t_a, input logic [31:0] t_b,
                         input logic [31:0] expected);
        op = t_op;
        a  = t_a;
        b  = t_b;

        #1;  // Wait 1ns

        assert (result === expected)
        else
            $fatal(
                1,
                "FAIL [%s]: a = 0x%08h b=0x%08h -> got 0x%08h, expected 0x%08h",
                t_op.name(),
                t_a,
                t_b,
                result,
                expected
            );
    endtask

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("alu_tb.vcd");
        $dumpvars(0, alu_tb);
`endif

        check(ALU_ADD, 32'd15, 32'd27, 32'd42);

        check(ALU_SUB, 32'd10, 32'd10, 32'd0);
        assert (zero === 1'b1)
        else $fatal(1, "FAIL: zero flag not asserted when result == 0");

        check(ALU_SLT, -32'sd5, 32'sd3, 32'd1);
        check(ALU_SLTU, 32'hFFFF_FFFB, 32'd3, 32'd0);

        check(ALU_SRA, 32'h8000_0000, 32'd4, 32'hF800_0000);
        check(ALU_SRL, 32'h8000_0000, 32'd4, 32'h0800_0000);

        // Vector instructions

        // (1,2,3,4) \cdot (4,-3,2,1) = 8
        check(ALU_VDOT4, 32'h01_02_03_04, 32'h04_FD_02_01, 32'h00_00_00_08);

        // (1,2,3,4) \cdot (4,253,2,1) = 520
        check(ALU_VDOT4U, 32'h01_02_03_04, 32'h04_FD_02_01, 32'd520);

        check(ALU_VADD4, 32'h11_22_33_44, 32'h44_33_22_11, 32'h55_55_55_55);

        $display("PASS: All ALU tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule
