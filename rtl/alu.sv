module alu
    import cpu_pkg::*;
(
    input  logic    [31:0] a,
    input  logic    [31:0] b,
    input  alu_op_e        op,
    output logic    [31:0] result,
    output logic           zero
);

    // ALU has no clock and no memory it is pure combinational logic
    always_comb begin
        case (op)
            ALU_ADD:  result = a + b;
            ALU_SUB:  result = a - b;
            ALU_SLL:  result = a << b[4:0];
            ALU_SLT:  result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;  // signed less than
            ALU_SLTU: result = a < b ? 32'd1 : 32'd0;
            ALU_XOR:  result = a ^ b;
            ALU_SRL:  result = a >> b[4:0];
            // Shifts bits right and fills the vacant top bits on the left with 0s.
            ALU_SRA:  result = $signed(a) >>> b[4:0];
            ALU_OR:   result = a | b;
            ALU_AND:  result = a & b;
            default:  result = 32'd0;
        endcase

        zero = (result == 32'd0);
    end

endmodule
