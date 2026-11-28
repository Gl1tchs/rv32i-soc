module decoder_tb;
    import cpu_pkg::*;

    logic [31:0] inst;
    logic [4:0] rs1, rs2, rd;
    logic       [2:0] funct3;

    alu_a_sel_e       alu_a_sel;
    logic             alu_b_sel;
    alu_op_e          alu_op;
    wb_sel_e          wb_sel;
    logic             reg_write;
    logic             mem_write;
    logic             mem_read;
    logic             branch;
    logic             jump;
    logic             jalr;
    logic             is_div;
    logic             div_signed;
    logic             div_rem;

`ifdef RUN_ALL_TB
    logic tb_done = 1'b0;
`endif

    decoder dut (.*);

    task automatic check(input string label, input logic [31:0] t_inst, input alu_a_sel_e exp_a_sel,
                         input logic exp_b_sel, input alu_op_e exp_alu_op,
                         input wb_sel_e exp_wb_sel, input logic exp_reg_write,
                         input logic exp_mem_write, input logic exp_mem_read,
                         input logic exp_branch, input logic exp_jump, input logic exp_jalr,
                         input logic exp_is_div = 1'b0, input logic exp_div_signed = 1'b0,
                         input logic exp_div_rem = 1'b0);
        inst = t_inst;
        #1;

        assert (alu_a_sel === exp_a_sel && alu_b_sel === exp_b_sel && alu_op === exp_alu_op &&
                wb_sel === exp_wb_sel && reg_write === exp_reg_write &&
                mem_write === exp_mem_write && mem_read === exp_mem_read &&
                branch === exp_branch && jump === exp_jump && jalr === exp_jalr &&
                is_div === exp_is_div && div_signed === exp_div_signed &&
                div_rem === exp_div_rem)
        else
            $fatal(
                1,
                "FAIL [decoder/%s]: inst=0x%08h a_sel=%s b_sel=%b op=%s wb=%s rw=%b mw=%b mr=%b br=%b j=%b jalr=%b div=%b/%b/%b",
                label,
                t_inst,
                alu_a_sel.name(),
                alu_b_sel,
                alu_op.name(),
                wb_sel.name(),
                reg_write,
                mem_write,
                mem_read,
                branch,
                jump,
                jalr,
                is_div,
                div_signed,
                div_rem
            );
    endtask

    function automatic logic [31:0] encode_r(input logic [6:0] _funct7, input logic [4:0] _rs2,
                                             input logic [4:0] _rs1, input logic [2:0] _funct3,
                                             input logic [4:0] _rd, input logic [6:0] _opcode);
        return {_funct7, _rs2, _rs1, _funct3, _rd, _opcode};
    endfunction

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("decoder_tb.vcd");
        $dumpvars(0, decoder_tb);
`endif

        // R-type instructions
        check("ADD", 32'h0020_81B3, ALU_A_RS1, 1'b0, ALU_ADD, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SUB", 32'h4020_81B3, ALU_A_RS1, 1'b0, ALU_SUB, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SLL", 32'h0020_91B3, ALU_A_RS1, 1'b0, ALU_SLL, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SLT", 32'h0020_A1B3, ALU_A_RS1, 1'b0, ALU_SLT, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SLTU", 32'h0020_B1B3, ALU_A_RS1, 1'b0, ALU_SLTU, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("XOR", 32'h0020_C1B3, ALU_A_RS1, 1'b0, ALU_XOR, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SRL", 32'h0020_D1B3, ALU_A_RS1, 1'b0, ALU_SRL, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SRA", 32'h4020_D1B3, ALU_A_RS1, 1'b0, ALU_SRA, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("OR", 32'h0020_E1B3, ALU_A_RS1, 1'b0, ALU_OR, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("AND", 32'h0020_F1B3, ALU_A_RS1, 1'b0, ALU_AND, WB_ALU, 1, 0, 0, 0, 0, 0);

        // RV32M Multiply & Divide instructions (funct7 = 7'b0000001, OP_REG = 7'b0110011)
        check("MUL", encode_r(7'b0000001, 5'd2, 5'd1, 3'b000, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_MUL, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("MULH", encode_r(7'b0000001, 5'd2, 5'd1, 3'b001, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_MULH, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("MULHSU", encode_r(7'b0000001, 5'd2, 5'd1, 3'b010, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_MULHSU, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("MULHU", encode_r(7'b0000001, 5'd2, 5'd1, 3'b011, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_MULHU, WB_ALU, 1, 0, 0, 0, 0, 0);

        check("DIV", encode_r(7'b0000001, 5'd2, 5'd1, 3'b100, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_ADD, WB_DIV, 1, 0, 0, 0, 0, 0, .exp_is_div(1'b1), .exp_div_signed(1'b1),
              .exp_div_rem(1'b0));
        check("DIVU", encode_r(7'b0000001, 5'd2, 5'd1, 3'b101, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_ADD, WB_DIV, 1, 0, 0, 0, 0, 0, .exp_is_div(1'b1), .exp_div_signed(1'b0),
              .exp_div_rem(1'b0));
        check("REM", encode_r(7'b0000001, 5'd2, 5'd1, 3'b110, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_ADD, WB_DIV, 1, 0, 0, 0, 0, 0, .exp_is_div(1'b1), .exp_div_signed(1'b1),
              .exp_div_rem(1'b1));
        check("REMU", encode_r(7'b0000001, 5'd2, 5'd1, 3'b111, 5'd3, 7'b0110011), ALU_A_RS1, 1'b0,
              ALU_ADD, WB_DIV, 1, 0, 0, 0, 0, 0, .exp_is_div(1'b1), .exp_div_signed(1'b0),
              .exp_div_rem(1'b1));

        // Custom R-Type instructions
        check("VDOT", encode_r(7'b0000000, 5'd2, 5'd1, 3'b000, 5'd3, 7'h0B  /* CUSTOM0 */),
              ALU_A_RS1, 1'b0, ALU_VDOT4, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("VDOTU", encode_r(7'b0000000, 5'd2, 5'd1, 3'b001, 5'd3, 7'h0B  /* CUSTOM0 */),
              ALU_A_RS1, 1'b0, ALU_VDOT4U, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("VADD4", encode_r(7'b0000000, 5'd2, 5'd1, 3'b010, 5'd3, 7'h0B  /* CUSTOM0 */),
              ALU_A_RS1, 1'b0, ALU_VADD4, WB_ALU, 1, 0, 0, 0, 0, 0);

        // Check register/funct3 field extraction on ADD x3, x1, x2
        inst = 32'h0020_81B3;
        #1;
        assert (rd === 5'd3 && rs1 === 5'd1 && rs2 === 5'd2 && funct3 === 3'b000)
        else
            $fatal(
                1,
                "FAIL [decoder]: Field extraction mismatch rd=%0d rs1=%0d rs2=%0d f3=%b",
                rd,
                rs1,
                rs2,
                funct3
            );

        // I-type ALU instructions (note: bit 30 ignored for ADDI, used for SRAI)
        check("ADDI", 32'h4010_8193, ALU_A_RS1, 1'b1, ALU_ADD, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SRLI", 32'h0040_D193, ALU_A_RS1, 1'b1, ALU_SRL, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("SRAI", 32'h4040_D193, ALU_A_RS1, 1'b1, ALU_SRA, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("ANDI", 32'h00F0_F193, ALU_A_RS1, 1'b1, ALU_AND, WB_ALU, 1, 0, 0, 0, 0, 0);

        // Load / Store
        check("LW", 32'h0000_A183, ALU_A_RS1, 1'b1, ALU_ADD, WB_MEM, 1, 0, 1, 0, 0, 0);
        check("SW", 32'h0020_A023, ALU_A_RS1, 1'b1, ALU_ADD, WB_ALU, 0, 1, 0, 0, 0, 0);

        // Branches
        check("BEQ", 32'h0020_8463, ALU_A_RS1, 1'b0, ALU_SUB, WB_ALU, 0, 0, 0, 1, 0, 0);
        check("BNE", 32'h0020_9463, ALU_A_RS1, 1'b0, ALU_SUB, WB_ALU, 0, 0, 0, 1, 0, 0);
        check("BLT", 32'h0020_C463, ALU_A_RS1, 1'b0, ALU_SLT, WB_ALU, 0, 0, 0, 1, 0, 0);
        check("BGE", 32'h0020_D463, ALU_A_RS1, 1'b0, ALU_SLT, WB_ALU, 0, 0, 0, 1, 0, 0);
        check("BLTU", 32'h0020_E463, ALU_A_RS1, 1'b0, ALU_SLTU, WB_ALU, 0, 0, 0, 1, 0, 0);
        check("BGEU", 32'h0020_F463, ALU_A_RS1, 1'b0, ALU_SLTU, WB_ALU, 0, 0, 0, 1, 0, 0);

        // Upper-immediate & Jumps
        check("LUI", 32'h1234_51B7, ALU_A_ZERO, 1'b1, ALU_ADD, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("AUIPC", 32'h1234_5197, ALU_A_PC, 1'b1, ALU_ADD, WB_ALU, 1, 0, 0, 0, 0, 0);
        check("JAL", 32'h0080_00EF, ALU_A_RS1, 1'b0, ALU_ADD, WB_PC4, 1, 0, 0, 0, 1, 0);
        check("JALR", 32'h0000_80E7, ALU_A_RS1, 1'b1, ALU_ADD, WB_PC4, 1, 0, 0, 0, 0, 1);

        // Unknown opcode -> safe NOP defaults
        check("ILLEGAL", 32'h0000_0000, ALU_A_RS1, 1'b0, ALU_ADD, WB_ALU, 0, 0, 0, 0, 0, 0);

        $display("PASS: All decoder tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule

