module uart_tx #(
    parameter int CLK_FREQ  = 27_000_000,
    parameter int BAUD_RATE = 115_200
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       tx_start,
    input  logic [7:0] tx_data,
    output logic       tx_busy,
    output logic       uart_tx
);

    localparam int CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;
    localparam int CNT_W = (CLKS_PER_BIT > 1) ? $clog2(CLKS_PER_BIT) : 1;
    localparam logic [CNT_W-1:0] BIT_MAX = CNT_W'(CLKS_PER_BIT - 1);

    logic [CNT_W-1:0] clk_cnt;
    logic [      3:0] bit_idx;
    logic [      9:0] shift_reg;
    logic             active;

    assign tx_busy = active;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active    <= 1'b0;
            uart_tx   <= 1'b1;  // Idle high
            clk_cnt   <= '0;
            bit_idx   <= 4'd0;
            shift_reg <= 10'h3FF;
        end else if (!active) begin
            uart_tx <= 1'b1;
            if (tx_start) begin
                // Frame: {stop_bit(1), data[7:0], start_bit(0)}
                shift_reg <= {1'b1, tx_data, 1'b0};
                active    <= 1'b1;
                clk_cnt   <= '0;
                bit_idx   <= 4'd0;
            end
        end else begin
            uart_tx <= shift_reg[0];
            if (clk_cnt == BIT_MAX) begin
                clk_cnt   <= '0;
                shift_reg <= {1'b1, shift_reg[9:1]};
                if (bit_idx == 4'd9) begin
                    active <= 1'b0;
                end else begin
                    bit_idx <= bit_idx + 4'd1;
                end
            end else begin
                clk_cnt <= clk_cnt + CNT_W'(1);
            end
        end
    end

endmodule
