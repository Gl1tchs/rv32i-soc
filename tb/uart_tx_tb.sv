module uart_tx_tb;

    localparam int CLK_FREQ     = 1_000_000;
    localparam int BAUD_RATE    = 100_000;
    localparam int CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;  // 10 cycles/bit

    logic       clk;
    logic       rst_n;
    logic       tx_start;
    logic [7:0] tx_data;
    logic       tx_busy;
    logic       uart_tx_line;
`ifdef RUN_ALL_TB
    logic       tb_done = 1'b0;
`endif

    uart_tx #(
        .CLK_FREQ (CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .tx_start(tx_start),
        .tx_data (tx_data),
        .tx_busy (tx_busy),
        .uart_tx (uart_tx_line)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // Receive one 8N1 frame on uart_tx_line and verify framing + data
    task automatic recv_and_check(input logic [7:0] expected);
        logic [7:0] rx;

        // Wait for start bit falling edge
        wait (uart_tx_line === 1'b0);

        // Sample start bit at mid-bit
        repeat (CLKS_PER_BIT / 2) @(posedge clk);
        assert (uart_tx_line === 1'b0)
        else $fatal(1, "FAIL [uart_tx]: Start bit not low at mid-bit");

        // Sample 8 data bits LSB-first
        for (int i = 0; i < 8; i++) begin
            repeat (CLKS_PER_BIT) @(posedge clk);
            rx[i] = uart_tx_line;
        end

        // Sample stop bit
        repeat (CLKS_PER_BIT) @(posedge clk);
        assert (uart_tx_line === 1'b1)
        else $fatal(1, "FAIL [uart_tx]: Stop bit not high (expected 0x%02h)", expected);

        assert (rx === expected)
        else $fatal(1, "FAIL [uart_tx]: Received 0x%02h, expected 0x%02h", rx, expected);
    endtask

    task automatic send_and_verify(input logic [7:0] b);
        fork
            begin
                @(negedge clk);
                assert (tx_busy === 1'b0)
                else $fatal(1, "FAIL [uart_tx]: Busy before sending 0x%02h", b);
                tx_data  = b;
                tx_start = 1'b1;
                @(posedge clk);
                #1;
                assert (tx_busy === 1'b1)
                else $fatal(1, "FAIL [uart_tx]: tx_busy not asserted after tx_start");
                @(negedge clk);
                tx_start = 1'b0;
                wait (tx_busy === 1'b0);
            end
            begin
                recv_and_check(b);
            end
        join
    endtask

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("uart_tx_tb.vcd");
        $dumpvars(0, uart_tx_tb);
`endif

        rst_n    = 1'b0;
        tx_start = 1'b0;
        tx_data  = 8'h00;

        repeat (3) @(posedge clk);
        #1;
        assert (uart_tx_line === 1'b1 && tx_busy === 1'b0)
        else $fatal(1, "FAIL [uart_tx]: Bad reset state (tx=%b busy=%b)", uart_tx_line, tx_busy);

        @(negedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // Verify multiple bit patterns back-to-back
        send_and_verify(8'h55);
        send_and_verify(8'hAA);
        send_and_verify(8'h00);
        send_and_verify(8'hFF);
        send_and_verify("H");
        send_and_verify("\n");

        // Verify tx_start while busy is ignored and does not corrupt frame
        fork
            begin
                @(negedge clk);
                tx_data  = 8'hA5;
                tx_start = 1'b1;
                @(posedge clk);
                @(negedge clk);
                tx_start = 1'b0;

                // Attempt bogus start mid-transmission
                repeat (CLKS_PER_BIT * 3) @(posedge clk);
                @(negedge clk);
                tx_data  = 8'h3C;
                tx_start = 1'b1;
                @(posedge clk);
                @(negedge clk);
                tx_start = 1'b0;

                wait (tx_busy === 1'b0);
            end
            begin
                recv_and_check(8'hA5);
            end
        join

        $display("PASS: All uart_tx tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule
