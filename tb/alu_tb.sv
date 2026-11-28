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
                "FAIL [alu/%s]: a=0x%08h b=0x%08h -> got 0x%08h, expected 0x%08h",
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
        else $fatal(1, "FAIL [alu]: zero flag not asserted when result == 0");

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

        // Multiplication instructions

        // MUL: Basic signed & wraparound
        check(ALU_MUL, 32'd7, 32'd6, 32'd42);
        check(ALU_MUL, -32'sd7, 32'd6, -32'sd42);
        check(ALU_MUL, 32'h8000_0000, 32'd2, 32'd0);

        // MULH: Upper 32 bits of signed x signed
        // (-1) * (-1) = +1 -> high32 = 0x0000_0000
        check(ALU_MULH, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'h0000_0000);
        // (-2) * (3) = -6 -> 64-bit: 0xFFFF_FFFF_FFFF_FFFA -> high32 = 0xFFFF_FFFF
        check(ALU_MULH, -32'sd2, 32'sd3, 32'hFFFF_FFFF);
        // INT32_MIN (-2^31) * INT32_MIN (-2^31) = +2^62 -> high32 = 0x4000_0000
        check(ALU_MULH, 32'h8000_0000, 32'h8000_0000, 32'h4000_0000);

        // MULHSU: Upper 32 bits of signed(a) x unsigned(b)
        // (-2) * (2^31 = 0x8000_0000) = -2^32 -> 64-bit: 0xFFFF_FFFF_0000_0000
        check(ALU_MULHSU, -32'sd2, 32'h8000_0000, 32'hFFFF_FFFF);
        // (-1) * (0xFFFF_FFFF) = -(2^32 - 1) -> 64-bit: 0xFFFF_FFFF_0000_0001
        check(ALU_MULHSU, -32'sd1, 32'hFFFF_FFFF, 32'hFFFF_FFFF);
        // (+2) * (0x8000_0000) = +2^32 -> high32 = 0x0000_0001 (proves b is NOT sign-extended)
        check(ALU_MULHSU, 32'sd2, 32'h8000_0000, 32'h0000_0001);

        // MULHU: Upper 32 bits of unsigned(a) x unsigned(b)
        // (2^32 - 1) * (2^32 - 1) = 2^64 - 2^33 + 1 -> high32 = 0xFFFF_FFFE
        check(ALU_MULHU, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFE);
        // (2^31) * (2^31) = 2^62 -> high32 = 0x4000_0000
        check(ALU_MULHU, 32'h8000_0000, 32'h8000_0000, 32'h4000_0000);

        $display("PASS: All alu tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule
