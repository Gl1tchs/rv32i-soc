// Immediate generator

module imm_gen
    import cpu_pkg::*;
(
    input  logic [31:0] inst,
    output logic [31:0] imm
);
    always_comb begin
        case (opcode_e'(inst[6:0]))
            // I-type (addi, lw, jalr): 12-bit signed immediate in inst[31:20]
            OP_IMM, OP_LOAD, OP_JALR: begin
                imm = {{20{inst[31]}}, inst[31:20]};
            end

            // S-type (sw, sh, sb): 12-bit signed immediate split across [31:25] and [11:7]
            OP_STORE: begin
                imm = {{20{inst[31]}}, inst[31:25], inst[11:7]};
            end

            // B-type (beq, bne, blt, bge, bltu, bgeu): 13-bit signed branch offset
            OP_BRANCH: begin
                imm = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
            end

            // U-type (lui, auipc): upper 20 bits in [31:12], lower 12 bits zeroed
            OP_LUI, OP_AUIPC: begin
                imm = {inst[31:12], 12'd0};
            end

            // J-type (jal): 21-bit signed jump offset
            OP_JAL: begin
                imm = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
            end

            // R-type (add, sub, etc.) or unknown opcodes use no immediate
            default: begin
                imm = 32'd0;
            end
        endcase
    end
endmodule
