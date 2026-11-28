module imm_gen_tb;

    logic [31:0] inst;
    logic [31:0] imm;
`ifdef RUN_ALL_TB
    logic        tb_done = 1'b0;
`endif

    imm_gen dut (.*);

    // Helper task to drive an instruction and assert the expected immediate
    task automatic check(input string label, input logic [31:0] t_inst,
                         input logic [31:0] expected);
        inst = t_inst;
        #1;  // Let combinational logic settle

        assert (imm === expected)
        else
            $fatal(
                1,
                "FAIL [imm_gen/%s]: inst=0x%08h -> got 0x%08h, expected 0x%08h",
                label,
                t_inst,
                imm,
                expected
            );
    endtask

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("imm_gen_tb.vcd");
        $dumpvars(0, imm_gen_tb);
`endif

        // 1. I-type positive: addi x2, x0, 42
        check("I-type (+42)", 32'h02A0_0113, 32'd42);

        // 2. I-type negative (sign extension): addi x2, x0, -5
        check("I-type (-5)", 32'hFFB0_0113, -32'sd5);

        // 3. I-type load: lw x3, -16(x1)
        check("I-type load", 32'hFF00_A183, -32'sd16);

        // 4. S-type store (split immediate): sw x2, -12(x1)
        check("S-type (-12)", 32'hFE20_AA23, -32'sd12);

        // 5. B-type branch forward (+8 bytes): beq x1, x2, +8
        check("B-type (+8)", 32'h0020_8463, 32'd8);

        // 6. B-type branch backward (-8 bytes): beq x1, x2, -8
        check("B-type (-8)", 32'hFE20_8CE3, -32'sd8);

        // 7. U-type upper immediate: lui x5, 0x12345 -> 0x12345000
        check("U-type (LUI)", 32'h1234_52B7, 32'h1234_5000);

        // 8. J-type jump backward (-4 bytes, self-loop): jal x0, -4
        check("J-type (-4)", 32'hFFDF_F06F, -32'sd4);

        // 9. R-type (no immediate): add x3, x1, x2 -> must output 0
        check("R-type (none)", 32'h0020_81B3, 32'd0);

        $display("PASS: All imm_gen tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule

