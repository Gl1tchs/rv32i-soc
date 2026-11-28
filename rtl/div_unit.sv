module div_unit
    import cpu_pkg::*;
(
    input  logic        clk,
    input  logic        rst_n,
    input  logic        start,      // 1 when current instruction is DIV/DIVU/REM/REMU
    input  logic        is_signed,  // 1 for DIV/REM, 0 for DIVU/REMU
    input  logic        is_rem,     // 1 for REM/REMU, 0 for DIV/DIVU
    input  logic [31:0] a,          // rs1 (dividend)
    input  logic [31:0] b,          // rs2 (divisor)
    output logic [31:0] result,
    output logic        stall       // 1 while dividing
);
    typedef enum logic [1:0] {
        IDLE = 2'b00,
        RUN  = 2'b01,
        DONE = 2'b10
    } state_e;

    state_e        state;
    logic   [ 5:0] count;
    logic   [31:0] dividend;
    logic   [31:0] divisor;
    logic   [31:0] quotient;
    logic   [31:0] remainder;
    logic          quot_neg;
    logic          rem_neg;
    logic          res_is_rem;
    logic          start_q;
    logic          start_pulse;

    // Trial subtraction for restoring division step
    logic   [32:0] rem_shifted;
    logic   [32:0] diff;
    assign rem_shifted = {1'b0, remainder[30:0], dividend[31]};
    assign diff        = rem_shifted - {1'b0, divisor};

    // Rising-edge start detection (clears on DONE cycle so back-to-back ops start cleanly
    // while preventing re-triggering on a lingering start level)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            start_q <= 1'b0;
        else
            start_q <= start && (state != DONE);
    end

    assign start_pulse = start && !start_q;

    // Stall CPU whenever a division instruction is active and not yet in DONE state
    assign stall       = start && (state != DONE);

    // Final signed/unsigned output selection
    logic [31:0] final_quot;
    logic [31:0] final_rem;

    assign final_quot = quot_neg ? (~quotient + 32'd1) : quotient;
    assign final_rem  = rem_neg ? (~remainder + 32'd1) : remainder;
    assign result     = res_is_rem ? final_rem : final_quot;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            count      <= 6'd0;
            dividend   <= 32'd0;
            divisor    <= 32'd0;
            quotient   <= 32'd0;
            remainder  <= 32'd0;
            quot_neg   <= 1'b0;
            rem_neg    <= 1'b0;
            res_is_rem <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    if (start_pulse) begin
                        res_is_rem <= is_rem;

                        // Division by zero (RISC-V spec: quot = -1, rem = a)
                        if (b == 32'd0) begin
                            quotient  <= 32'hFFFF_FFFF;
                            remainder <= a;
                            quot_neg  <= 1'b0;
                            rem_neg   <= 1'b0;
                            state     <= DONE;
                        end  // Case 2: Signed overflow INT32_MIN / -1 (quot = INT32_MIN, rem = 0)
                        else if (is_signed && (a == 32'h8000_0000) && (b == 32'hFFFF_FFFF)) begin
                            quotient  <= 32'h8000_0000;
                            remainder <= 32'd0;
                            quot_neg  <= 1'b0;
                            rem_neg   <= 1'b0;
                            state     <= DONE;
                        end  // Case 3: Normal 32-cycle division
                        else begin
                            dividend  <= (is_signed && a[31]) ? (~a + 32'd1) : a;
                            divisor   <= (is_signed && b[31]) ? (~b + 32'd1) : b;
                            quotient  <= 32'd0;
                            remainder <= 32'd0;
                            quot_neg  <= is_signed && (a[31] ^ b[31]);
                            rem_neg   <= is_signed && a[31];
                            count     <= 6'd32;
                            state     <= RUN;
                        end
                    end
                end

                RUN: begin
                    dividend <= {dividend[30:0], 1'b0};
                    if (!diff[32]) begin
                        // rem_shifted >= divisor
                        remainder <= diff[31:0];
                        quotient  <= {quotient[30:0], 1'b1};
                    end else begin
                        remainder <= rem_shifted[31:0];
                        quotient  <= {quotient[30:0], 1'b0};
                    end

                    if (count == 6'd1) begin
                        state <= DONE;
                    end else begin
                        count <= count - 6'd1;
                    end
                end

                DONE: begin
                    // On this cycle stall == 0, so cpu_core writes result to rd and advances PC
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
