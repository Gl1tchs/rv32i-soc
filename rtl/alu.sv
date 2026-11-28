module alu
    import cpu_pkg::*;
(
    input  logic    [31:0] a,
    input  logic    [31:0] b,
    input  alu_op_e        op,
    output logic    [31:0] result,
    output logic           zero
);
    logic signed [32:0] mul_a;
    logic signed [32:0] mul_b;
    logic signed [65:0] mul_prod;

    // ALU has no clock and no memory it is pure combinational logic
    always_comb begin
        mul_a = 33'sd0;
        mul_b = 33'sd0;

        case (op)
            ALU_MUL, ALU_MULH: begin
                mul_a = $signed({a[31], a});
                mul_b = $signed({b[31], b});
            end
            ALU_MULHSU: begin
                mul_a = $signed({a[31], a});
                mul_b = $signed({1'b0, b});
            end
            ALU_MULHU: begin
                mul_a = $signed({1'b0, a});
                mul_b = $signed({1'b0, b});
            end
            default: begin
                mul_a = 33'sd0;
                mul_b = 33'sd0;
            end
        endcase

        mul_prod = mul_a * mul_b;

        case (op)
            ALU_ADD: result = a + b;
            ALU_SUB: result = a - b;
            ALU_SLL: result = a << b[4:0];
            ALU_SLT: result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;  // signed less than
            ALU_SLTU: result = a < b ? 32'd1 : 32'd0;
            ALU_XOR: result = a ^ b;
            ALU_SRL: result = a >> b[4:0];
            // Shifts bits right and fills the vacant top bits on the left with 0s.
            ALU_SRA: result = $signed(a) >>> b[4:0];
            ALU_OR: result = a | b;
            ALU_AND: result = a & b;
            ALU_VDOT4: begin
                result = '0;
                for (int i = 0; i < 4; i++) begin
                    result = $signed(result) + $signed(a[i*8+:8]) * $signed(b[i*8+:8]);
                end
            end
            ALU_VDOT4U: begin
                result = '0;
                for (int i = 0; i < 4; i++) begin
                    result += a[i*8+:8] * b[i*8+:8];
                end
            end
            ALU_VADD4: begin
                result = {
                    8'(a[31:24] + b[31:24]),
                    8'(a[23:16] + b[23:16]),
                    8'(a[15:8] + b[15:8]),
                    8'(a[7:0] + b[7:0])
                };
            end
            ALU_MUL: result = mul_prod[31:0];
            ALU_MULH, ALU_MULHSU, ALU_MULHU: result = mul_prod[63:32];
            default: result = 32'd0;
        endcase

        zero = (result == 32'd0);
    end

    logic _unused_mul_prod;
    assign _unused_mul_prod = &{1'b0, mul_prod[65:64]};

endmodule
