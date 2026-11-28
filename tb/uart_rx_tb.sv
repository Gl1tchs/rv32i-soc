module uart_rx_tb;

    localparam int CLK_FREQ     = 1_000_000;
    localparam int BAUD_RATE    = 100_000;
    localparam int CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;  // 10 cycles/bit

    logic       clk;
    logic       rst_n;
    logic       uart_rx_line;
    logic [7:0] rx_data;
    logic       rx_valid;
`ifdef RUN_ALL_TB
    logic       tb_done = 1'b0;
`endif

    uart_rx #(
        .CLK_FREQ (CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .uart_rx (uart_rx_line),
        .rx_data (rx_data),
        .rx_valid(rx_valid)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    task automatic drive_uart_byte(input logic [7:0] b);
        // Start bit (0)
        uart_rx_line = 1'b0;
        repeat (CLKS_PER_BIT) @(posedge clk);

        // 8 data bits LSB-first
        for (int i = 0; i < 8; i++) begin
            uart_rx_line = b[i];
            repeat (CLKS_PER_BIT) @(posedge clk);
        end

        // Stop bit (1)
        uart_rx_line = 1'b1;
        repeat (CLKS_PER_BIT) @(posedge clk);
    endtask

    task automatic send_and_check(input logic [7:0] expected);
        logic       got_valid;
        logic [7:0] captured;
        got_valid = 1'b0;
        captured  = 8'h00;

        fork
            begin
                drive_uart_byte(expected);
            end
            begin
                while (!got_valid) begin
                    @(posedge clk);
                    if (rx_valid) begin
                        got_valid = 1'b1;
                        captured  = rx_data;
                    end
                end
            end
            begin
                repeat (CLKS_PER_BIT * 14) @(posedge clk);
                $fatal(1, "FAIL [uart_rx]: Timeout waiting for byte 0x%02h", expected);
            end
        join_any
        disable fork;

        assert (captured === expected)
        else $fatal(1, "FAIL [uart_rx]: Got 0x%02h, expected 0x%02h", captured, expected);

        // Ensure rx_valid is a single-cycle pulse
        @(posedge clk);
        #1;
        assert (rx_valid === 1'b0)
        else $fatal(1, "FAIL [uart_rx]: rx_valid stayed high for more than 1 cycle");
    endtask

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("uart_rx_tb.vcd");
        $dumpvars(0, uart_rx_tb);
`endif

        rst_n        = 1'b0;
        uart_rx_line = 1'b1;

        repeat (3) @(posedge clk);
        #1;
        assert (rx_valid === 1'b0)
        else $fatal(1, "FAIL [uart_rx]: rx_valid high during reset");

        @(negedge clk);
        rst_n = 1'b1;
        repeat (3) @(posedge clk);

        // 1. Standard bit patterns back-to-back
        send_and_check(8'h55);
        send_and_check(8'hAA);
        send_and_check(8'h00);
        send_and_check(8'hFF);
        send_and_check("R");
        send_and_check("V");
        send_and_check("B");
        send_and_check("L");

        // 2. Short low glitch (< half bit) must be ignored
        uart_rx_line = 1'b0;
        repeat (2) @(posedge clk);
        uart_rx_line = 1'b1;
        for (int i = 0; i < CLKS_PER_BIT * 12; i++) begin
            @(posedge clk);
            assert (rx_valid === 1'b0)
            else $fatal(1, "FAIL [uart_rx]: False byte triggered by short glitch");
        end

        // 3. Framing error (bad stop bit = 0) must not emit rx_valid, and must recover once idle
        uart_rx_line = 1'b0;  // start
        repeat (CLKS_PER_BIT) @(posedge clk);
        for (int i = 0; i < 8; i++) begin
            uart_rx_line = 1'b1;  // 0xFF
            repeat (CLKS_PER_BIT) @(posedge clk);
        end
        uart_rx_line = 1'b0;  // bad stop bit!
        for (int i = 0; i < CLKS_PER_BIT * 2; i++) begin
            @(posedge clk);
            assert (rx_valid === 1'b0)
            else $fatal(1, "FAIL [uart_rx]: Emitted rx_valid on framing error");
        end
        uart_rx_line = 1'b1;  // return idle
        repeat (CLKS_PER_BIT * 2) @(posedge clk);

        // 4. Valid byte right after framing error recovery
        send_and_check(8'h3C);

        $display("PASS: All uart_rx tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule
