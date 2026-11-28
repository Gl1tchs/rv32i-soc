module uart_bootloader_tb;

    localparam int IMEM_WORDS     = 64;  // 256 bytes max
    localparam int TIMEOUT_CYCLES = 40;

    logic        clk;
    logic        rst_n;
    logic        rx_valid;
    logic [ 7:0] rx_data;
    logic        tx_busy;
    logic        tx_start;
    logic [ 7:0] tx_data;
    logic        imem_we;
    logic [31:0] imem_waddr;
    logic [31:0] imem_wdata;
    logic        boot_active;
    logic        hold_cpu;
    logic [ 5:0] status_led;
`ifdef RUN_ALL_TB
    logic        tb_done = 1'b0;
`endif

    uart_bootloader #(
        .IMEM_WORDS    (IMEM_WORDS),
        .TIMEOUT_CYCLES(TIMEOUT_CYCLES)
    ) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx_valid   (rx_valid),
        .rx_data    (rx_data),
        .tx_busy    (tx_busy),
        .tx_start   (tx_start),
        .tx_data    (tx_data),
        .imem_we    (imem_we),
        .imem_waddr (imem_waddr),
        .imem_wdata (imem_wdata),
        .boot_active(boot_active),
        .hold_cpu   (hold_cpu),
        .status_led (status_led)
    );

    // Simple behavioral IMEM model capturing bootloader writes
    logic [31:0] mem[0:IMEM_WORDS-1];
    always_ff @(posedge clk) begin
        if (imem_we) begin
            assert (imem_waddr[31:8] === 24'd0 && imem_waddr[1:0] === 2'b00)
            else $fatal(1, "FAIL [uart_bootloader]: Unaligned or out-of-range imem_waddr=0x%08h", imem_waddr);
            mem[imem_waddr[7:2]] <= imem_wdata;
        end
    end

    // Simple behavioral UART TX model (busy for 4 cycles per byte, records sent bytes)
    logic [7:0] tx_log[$];
    int         tx_cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_busy <= 1'b0;
            tx_cnt  <= 0;
        end else if (!tx_busy) begin
            if (tx_start) begin
                tx_log.push_back(tx_data);
                tx_busy <= 1'b1;
                tx_cnt  <= 3;
            end
        end else begin
            if (tx_cnt == 0) begin
                tx_busy <= 1'b0;
            end else begin
                tx_cnt <= tx_cnt - 1;
            end
        end
    end

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // Reference IEEE 802.3 CRC-32 update
    function automatic logic [31:0] crc32_step(input logic [31:0] c_in, input logic [7:0] b);
        logic [31:0] c;
        c = c_in ^ {24'd0, b};
        for (int i = 0; i < 8; i++) begin
            c = c[0] ? ((c >> 1) ^ 32'hEDB8_8320) : (c >> 1);
        end
        return c;
    endfunction

    task automatic send_byte(input logic [7:0] b);
        @(negedge clk);
        rx_data  = b;
        rx_valid = 1'b1;
        @(posedge clk);
        @(negedge clk);
        rx_valid = 1'b0;
        repeat (2) @(posedge clk);
    endtask

    task automatic expect_reply(input logic [7:0] expected_status);
        int wait_cyc = 0;
        while ((tx_log.size() < 2) || boot_active) begin
            @(posedge clk);
            wait_cyc++;
            if (wait_cyc > 200) begin
                $fatal(1, "FAIL [uart_bootloader]: Timeout waiting for reply 0x%02h (tx_log=%0d, boot_active=%b)",
                       expected_status, tx_log.size(), boot_active);
            end
        end
        assert (tx_log[0] === 8'hA5 && tx_log[1] === expected_status)
        else $fatal(1, "FAIL [uart_bootloader]: Reply got [0x%02h, 0x%02h], expected [0xA5, 0x%02h]",
                    tx_log[0], tx_log[1], expected_status);
        tx_log.delete();
    endtask

    task automatic send_packet(
        input logic [ 7:0] payload[],
        input logic [31:0] len_override,
        input logic        corrupt_crc
    );
        logic [31:0] crc;
        logic [31:0] pkt_len;
        logic [31:0] final_crc;

        pkt_len = (len_override != 32'hFFFF_FFFF) ? len_override : payload.size();
        crc     = 32'hFFFF_FFFF;

        // Magic "RVBL"
        send_byte("R");
        send_byte("V");
        send_byte("B");
        send_byte("L");

        // 32-bit little-endian length
        for (int i = 0; i < 4; i++) begin
            logic [7:0] lb;
            lb  = pkt_len[i*8 +: 8];
            crc = crc32_step(crc, lb);
            send_byte(lb);
        end

        // Payload bytes (only sent if len_override wasn't invalid-length test)
        if ((pkt_len > 0) && (pkt_len <= IMEM_WORDS * 4)) begin
            for (int i = 0; i < payload.size(); i++) begin
                crc = crc32_step(crc, payload[i]);
                send_byte(payload[i]);
            end

            final_crc = ~crc;
            if (corrupt_crc) final_crc ^= 32'h0000_0001;

            for (int i = 0; i < 4; i++) begin
                send_byte(final_crc[i*8 +: 8]);
            end
        end
    endtask

    initial begin
        logic [7:0] img1[];
        logic [7:0] img2[];

`ifndef RUN_ALL_TB
        $dumpfile("uart_bootloader_tb.vcd");
        $dumpvars(0, uart_bootloader_tb);
`endif

        rst_n    = 1'b0;
        rx_valid = 1'b0;
        rx_data  = 8'h00;
        for (int i = 0; i < IMEM_WORDS; i++) mem[i] = 32'hDEAD_BEEF;

        repeat (3) @(posedge clk);
        #1;
        assert (boot_active === 1'b0 && hold_cpu === 1'b0 && imem_we === 1'b0)
        else $fatal(1, "FAIL [uart_bootloader]: Bad reset state");

        @(negedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // 1. Noise & partial prefix before valid magic ("R", "RV", "RVX", "R" before "RVBL")
        send_byte("X");
        send_byte("R");
        send_byte("R");
        send_byte("V");
        send_byte("X");
        send_byte("R");
        send_byte("V");
        send_byte("B");
        send_byte("X");
        assert (boot_active === 1'b0 && hold_cpu === 1'b0)
        else $fatal(1, "FAIL [uart_bootloader]: Triggered on non-magic noise");

        // 2. Valid 8-byte (2-word) image preceded by extra 'R' (tests KMP overlap)
        send_byte("R");
        img1 = '{8'h11, 8'h22, 8'h33, 8'h44, 8'hAA, 8'hBB, 8'hCC, 8'hDD};
        send_packet(img1, 32'hFFFF_FFFF, 1'b0);
        expect_reply("K");
        #1;
        assert (hold_cpu === 1'b0 && boot_active === 1'b0)
        else $fatal(1, "FAIL [uart_bootloader]: CPU not released after valid upload");
        assert (mem[0] === 32'h4433_2211 && mem[1] === 32'hDDCC_BBAA)
        else $fatal(1, "FAIL [uart_bootloader]: IMEM mismatch (mem[0]=%h mem[1]=%h)", mem[0], mem[1]);

        // 3. Invalid length (0 and > MAX_BYTES) -> 'L', IMEM untouched, CPU released
        send_packet(img1, 32'd0, 1'b0);
        expect_reply("L");
        #1;
        assert (hold_cpu === 1'b0)
        else $fatal(1, "FAIL [uart_bootloader]: hold_cpu stuck high after len=0 error");

        send_packet(img1, 32'(IMEM_WORDS * 4 + 4), 1'b0);
        expect_reply("L");
        #1;
        assert (hold_cpu === 1'b0 && mem[0] === 32'h4433_2211)
        else $fatal(1, "FAIL [uart_bootloader]: Overflow length corrupted state/IMEM");

        // 4. CRC mismatch -> 'C', CPU stays held in reset (imem_dirty == 1), error LED set
        img2 = '{8'h01, 8'h02, 8'h03, 8'h04, 8'h05};  // unaligned 5 bytes!
        send_packet(img2, 32'hFFFF_FFFF, 1'b1);
        expect_reply("C");
        #1;
        assert (hold_cpu === 1'b1 && boot_active === 1'b0 && status_led === 6'b110011)
        else $fatal(1, "FAIL [uart_bootloader]: CPU not held after CRC error");

        // 5. Inter-byte timeout mid-packet -> 'T', returns to IDLE
        send_byte("R");
        send_byte("V");
        send_byte("B");
        send_byte("L");
        send_byte(8'h04);  // only 1 length byte, then stall!
        repeat (TIMEOUT_CYCLES + 5) @(posedge clk);
        expect_reply("T");
        #1;
        assert (hold_cpu === 1'b1 && boot_active === 1'b0)
        else $fatal(1, "FAIL [uart_bootloader]: Bad state after timeout");

        // 6. Valid unaligned 5-byte upload recovers from error & pads final word with zeros
        send_packet(img2, 32'hFFFF_FFFF, 1'b0);
        expect_reply("K");
        #1;
        assert (hold_cpu === 1'b0 && boot_active === 1'b0)
        else $fatal(1, "FAIL [uart_bootloader]: Failed to release CPU after recovery upload");
        assert (mem[0] === 32'h0403_0201 && mem[1] === 32'h0000_0005)
        else $fatal(1, "FAIL [uart_bootloader]: Unaligned IMEM mismatch (mem[0]=%h mem[1]=%h)",
                    mem[0], mem[1]);

        $display("PASS: All uart_bootloader tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule
