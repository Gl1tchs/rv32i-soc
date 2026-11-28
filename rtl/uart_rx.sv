module uart_rx #(
    parameter int CLK_FREQ  = 27_000_000,
    parameter int BAUD_RATE = 115_200
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       uart_rx,
    output logic [7:0] rx_data,
    output logic       rx_valid
);

    localparam int CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;
    localparam int CNT_W = (CLKS_PER_BIT > 1) ? $clog2(CLKS_PER_BIT) : 1;
    localparam logic [CNT_W-1:0] BIT_MAX = CNT_W'(CLKS_PER_BIT - 1);
    localparam logic [CNT_W-1:0] HALF_BIT_MAX = (CLKS_PER_BIT >= 2)
                                                ? CNT_W'((CLKS_PER_BIT / 2) - 1)
                                                : CNT_W'(0);

    typedef enum logic [2:0] {
        ST_IDLE      = 3'd0,
        ST_START     = 3'd1,
        ST_DATA      = 3'd2,
        ST_STOP      = 3'd3,
        ST_WAIT_IDLE = 3'd4
    } state_e;

    // Two-stage synchronizer for asynchronous UART RX input
    logic rx_sync1, rx_sync2;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync1 <= 1'b1;
            rx_sync2 <= 1'b1;
        end else begin
            rx_sync1 <= uart_rx;
            rx_sync2 <= rx_sync1;
        end
    end

    state_e             state;
    logic   [CNT_W-1:0] clk_cnt;
    logic   [      2:0] bit_idx;
    logic   [      7:0] shift_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= ST_IDLE;
            clk_cnt   <= '0;
            bit_idx   <= 3'd0;
            shift_reg <= 8'h00;
            rx_data   <= 8'h00;
            rx_valid  <= 1'b0;
        end else begin
            rx_valid <= 1'b0;

            case (state)
                ST_IDLE: begin
                    if (rx_sync2 == 1'b0) begin
                        clk_cnt <= '0;
                        state   <= ST_START;
                    end
                end

                ST_START: begin
                    if (clk_cnt == HALF_BIT_MAX) begin
                        if (rx_sync2 == 1'b0) begin
                            clk_cnt <= '0;
                            bit_idx <= 3'd0;
                            state   <= ST_DATA;
                        end else begin
                            // False start / glitch
                            state <= ST_IDLE;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + CNT_W'(1);
                    end
                end

                ST_DATA: begin
                    if (clk_cnt == BIT_MAX) begin
                        clk_cnt   <= '0;
                        shift_reg <= {rx_sync2, shift_reg[7:1]};
                        if (bit_idx == 3'd7) begin
                            state <= ST_STOP;
                        end else begin
                            bit_idx <= bit_idx + 3'd1;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + CNT_W'(1);
                    end
                end

                ST_STOP: begin
                    if (clk_cnt == BIT_MAX) begin
                        clk_cnt <= '0;
                        if (rx_sync2 == 1'b1) begin
                            rx_data  <= shift_reg;
                            rx_valid <= 1'b1;
                            state    <= ST_IDLE;
                        end else begin
                            // Framing error or break: wait for line to return idle high
                            state <= ST_WAIT_IDLE;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + CNT_W'(1);
                    end
                end

                ST_WAIT_IDLE: begin
                    if (rx_sync2 == 1'b1) begin
                        state <= ST_IDLE;
                    end
                end

                default: begin
                    state <= ST_IDLE;
                end
            endcase
        end
    end

endmodule
