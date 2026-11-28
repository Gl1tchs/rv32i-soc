module decoder
    import cpu_pkg::*;
(
    input logic [31:0] inst,

    // Fixed bitfields extracted from inst
    output logic [4:0] rs1,
    output logic [4:0] rs2,
    output logic [4:0] rd,
    output logic [2:0] funct3,

    // Datapath multiplexer & ALU controls
    output alu_a_sel_e alu_a_sel,
    output logic       alu_b_sel,  // 0 = rs2, 1 = imm
    output alu_op_e    alu_op,
    output wb_sel_e    wb_sel,

    // State write & control-flow enables
    output logic reg_write,  // 1 = write rd in regfile
    output logic mem_write,  // 1 = store to DMEM
    output logic mem_read,   // 1 = load from DMEM
    output logic branch,     // 1 = conditional branch (OP_BRANCH)
    output logic jump,       // 1 = unconditional PC-relative jump (OP_JAL)
    output logic jalr,       // 1 = register-indirect jump (OP_JALR)

    output logic is_div,
    output logic div_signed,
    output logic div_rem
);

    logic [6:0] opcode;
    logic [6:0] funct7;

    assign opcode = inst[6:0];
    assign rd     = inst[11:7];
    assign funct3 = inst[14:12];
    assign rs1    = inst[19:15];
    assign rs2    = inst[24:20];
    assign funct7 = inst[31:25];

    logic _unused_funct7;
    assign _unused_funct7 = &{1'b0, funct7[6], funct7[4:0]};

    always_comb begin
        // Safe defaults (prevents latches; NOP behavior by default)
        alu_a_sel  = ALU_A_RS1;
        alu_b_sel  = 1'b0;
        alu_op     = ALU_ADD;
        wb_sel     = WB_ALU;
        reg_write  = 1'b0;
        mem_write  = 1'b0;
        mem_read   = 1'b0;
        branch     = 1'b0;
        jump       = 1'b0;
        jalr       = 1'b0;
        is_div     = 1'b0;
        div_signed = 1'b0;
        div_rem    = 1'b0;

        case (opcode_e'(opcode))
            // R-type register-register ALU ops (add, sub, sll, slt, sltu, xor, srl, sra, or, and)
            OP_REG: begin
                reg_write = 1'b1;
                alu_b_sel = 1'b0;
                if (funct7 == F7_MULDIV) begin
                    case (funct3)
                        F3_ADD_SUB: alu_op = ALU_MUL;
                        F3_SLL: alu_op = ALU_MULH;
                        F3_SLT: alu_op = ALU_MULHSU;
                        F3_SLTU: alu_op = ALU_MULHU;
                        F3_XOR: begin
                            // DIV
                            is_div = 1'b1;
                            div_signed = 1'b1;
                            div_rem = 1'b0;
                            wb_sel = WB_DIV;
                        end
                        F3_SR: begin
                            // DIVU
                            is_div = 1'b1;
                            div_signed = 1'b0;
                            div_rem = 1'b0;
                            wb_sel = WB_DIV;
                        end
                        F3_OR: begin
                            // REM
                            is_div = 1'b1;
                            div_signed = 1'b1;
                            div_rem = 1'b1;
                            wb_sel = WB_DIV;
                        end
                        F3_AND: begin
                            // REMU
                            is_div = 1'b1;
                            div_signed = 1'b0;
                            div_rem = 1'b1;
                            wb_sel = WB_DIV;
                        end
                        default: alu_op = ALU_ADD;
                    endcase
                end else begin
                    case (funct3_alu_e'(funct3))
                        F3_ADD_SUB: alu_op = funct7[5] ? ALU_SUB : ALU_ADD;
                        F3_SLL:     alu_op = ALU_SLL;
                        F3_SLT:     alu_op = ALU_SLT;
                        F3_SLTU:    alu_op = ALU_SLTU;
                        F3_XOR:     alu_op = ALU_XOR;
                        F3_SR:      alu_op = funct7[5] ? ALU_SRA : ALU_SRL;
                        F3_OR:      alu_op = ALU_OR;
                        F3_AND:     alu_op = ALU_AND;
                        default:    alu_op = ALU_ADD;
                    endcase
                end
            end

            // I-type immediate ALU ops (addi, slti, sltiu, xori, ori, andi, slli, srli, srai)
            OP_IMM: begin
                reg_write = 1'b1;
                alu_b_sel = 1'b1;
                case (funct3_alu_e'(funct3))
                    F3_ADD_SUB: alu_op = ALU_ADD;  // No SUBI in RV32I
                    F3_SLL:     alu_op = ALU_SLL;
                    F3_SLT:     alu_op = ALU_SLT;
                    F3_SLTU:    alu_op = ALU_SLTU;
                    F3_XOR:     alu_op = ALU_XOR;
                    F3_SR:      alu_op = funct7[5] ? ALU_SRA : ALU_SRL;
                    F3_OR:      alu_op = ALU_OR;
                    F3_AND:     alu_op = ALU_AND;
                    default:    alu_op = ALU_ADD;
                endcase
            end

            // Loads (lb, lh, lw, lbu, lhu): rd = MEM[rs1 + imm]
            OP_LOAD: begin
                reg_write = 1'b1;
                alu_b_sel = 1'b1;
                alu_op    = ALU_ADD;
                mem_read  = 1'b1;
                wb_sel    = WB_MEM;
            end

            // Stores (sb, sh, sw): MEM[rs1 + imm] = rs2
            OP_STORE: begin
                alu_b_sel = 1'b1;
                alu_op    = ALU_ADD;
                mem_write = 1'b1;
            end

            // Conditional branches (beq, bne, blt, bge, bltu, bgeu)
            OP_BRANCH: begin
                branch    = 1'b1;
                alu_b_sel = 1'b0;
                case (funct3_branch_e'(funct3))
                    F3_BEQ, F3_BNE:   alu_op = ALU_SUB;  // check alu.zero
                    F3_BLT, F3_BGE:   alu_op = ALU_SLT;  // signed <
                    F3_BLTU, F3_BGEU: alu_op = ALU_SLTU;  // unsigned <
                    default:          alu_op = ALU_SUB;
                endcase
            end

            // Load Upper Immediate: rd = 0 + imm
            OP_LUI: begin
                reg_write = 1'b1;
                alu_a_sel = ALU_A_ZERO;
                alu_b_sel = 1'b1;
                alu_op    = ALU_ADD;
            end

            // Add Upper Immediate to PC: rd = PC + imm
            OP_AUIPC: begin
                reg_write = 1'b1;
                alu_a_sel = ALU_A_PC;
                alu_b_sel = 1'b1;
                alu_op    = ALU_ADD;
            end

            // Jump and Link: rd = PC + 4; PC = PC + imm
            OP_JAL: begin
                reg_write = 1'b1;
                jump      = 1'b1;
                wb_sel    = WB_PC4;
            end

            // Jump and Link Register: rd = PC + 4; PC = (rs1 + imm) & ~1
            OP_JALR: begin
                reg_write = 1'b1;
                jalr      = 1'b1;
                alu_b_sel = 1'b1;
                alu_op    = ALU_ADD;
                wb_sel    = WB_PC4;
            end

            OP_CUSTOM0: begin
                reg_write = 1'b1;
                jalr = 1'b0;
                alu_b_sel = 1'b0;
                wb_sel = WB_ALU;
                case (funct3_v4_e'(funct3))
                    F3_VDOT4:  alu_op = ALU_VDOT4;
                    F3_VDOT4U: alu_op = ALU_VDOT4U;
                    F3_VADD4:  alu_op = ALU_VADD4;
                    default:   alu_op = ALU_ADD;
                endcase
            end

            default: begin
                // Keep safe NOP defaults
            end
        endcase
    end

endmodule

