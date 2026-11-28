// Hardware UART Bootloader for RV32I SoC
//
// Protocol (115200 8N1, little-endian):
//   Host -> FPGA:
//     [4B] Magic:   "RVBL" (0x52, 0x56, 0x42, 0x4C)
//     [4B] Length:  uint32_t payload byte length (1 .. IMEM_WORDS * 4)
//     [NB] Payload: raw flat .bin image (padded with 0x00 to 32-bit word boundary)
//     [4B] CRC-32:  IEEE 802.3 CRC-32 over (Length[4B] || Payload[NB])
//
//   FPGA -> Host (2-byte framed reply):
//     [1B] Preamble: 0xA5
//     [1B] Status:   'K' (0x4B) OK - IMEM updated, CPU rebooted
//                    'L' (0x4C) Length error (0 or > IMEM size) - IMEM untouched
//                    'C' (0x43) CRC-32 mismatch - CPU held in reset awaiting retry
//                    'T' (0x54) Inter-byte timeout - awaiting retry
module uart_bootloader #(
    parameter int IMEM_WORDS     = 4096,
    parameter int TIMEOUT_CYCLES = 27_000_000
) (
    input logic clk,
    input logic rst_n,

    // UART RX stream
    input logic       rx_valid,
    input logic [7:0] rx_data,

    // UART TX handshaking (muxed to uart_tx while boot_active)
    input  logic       tx_busy,
    output logic       tx_start,
    output logic [7:0] tx_data,

    // IMEM write port
    output logic        imem_we,
    output logic [31:0] imem_waddr,
    output logic [31:0] imem_wdata,

    // SoC control & status
    output logic       boot_active,
    output logic       hold_cpu,
    output logic [5:0] status_led
);

    localparam logic [31:0] MAX_BYTES = 32'(IMEM_WORDS * 4);
    localparam int TO_W = (TIMEOUT_CYCLES > 1) ? $clog2(TIMEOUT_CYCLES + 1) : 1;
    localparam logic [TO_W-1:0] TO_MAX = TO_W'(TIMEOUT_CYCLES);

    localparam logic [7:0] MAGIC_0 = 8'h52;  // 'R'
    localparam logic [7:0] MAGIC_1 = 8'h56;  // 'V'
    localparam logic [7:0] MAGIC_2 = 8'h42;  // 'B'
    localparam logic [7:0] MAGIC_3 = 8'h4C;  // 'L'

    localparam logic [7:0] RSP_PREAMBLE = 8'hA5;
    localparam logic [7:0] RSP_OK = 8'h4B;  // 'K'
    localparam logic [7:0] RSP_ERR_LEN = 8'h4C;  // 'L'
    localparam logic [7:0] RSP_ERR_CRC = 8'h43;  // 'C'
    localparam logic [7:0] RSP_ERR_TO = 8'h54;  // 'T'

    typedef enum logic [3:0] {
        ST_IDLE     = 4'd0,
        ST_SYNC1    = 4'd1,
        ST_SYNC2    = 4'd2,
        ST_SYNC3    = 4'd3,
        ST_LEN0     = 4'd4,
        ST_LEN1     = 4'd5,
        ST_LEN2     = 4'd6,
        ST_LEN3     = 4'd7,
        ST_PAYLOAD  = 4'd8,
        ST_CRC0     = 4'd9,
        ST_CRC1     = 4'd10,
        ST_CRC2     = 4'd11,
        ST_CRC3     = 4'd12,
        ST_TX_WAIT  = 4'd13,
        ST_TX_START = 4'd14,
        ST_TX_DONE  = 4'd15
    } state_e;

    // Single-cycle IEEE 802.3 CRC-32 update (reflected polynomial 0xEDB88320)
    function automatic logic [31:0] crc32_update(input logic [31:0] crc_in,
                                                 input logic [7:0] data_byte);
        logic [31:0] c;
        c = crc_in ^ {24'd0, data_byte};
        for (int i = 0; i < 8; i++) begin
            if (c[0]) begin
                c = (c >> 1) ^ 32'hEDB8_8320;
            end else begin
                c = (c >> 1);
            end
        end
        return c;
    endfunction

    state_e            state;
    logic   [    31:0] payload_len;
    logic   [    31:0] bytes_rcvd;
    logic   [    31:0] wr_addr;
    logic   [    23:0] word_buf;
    logic   [     1:0] byte_lane;
    logic   [    31:0] crc_reg;
    logic   [    23:0] rx_crc;
    logic   [TO_W-1:0] timeout_cnt;
    logic   [     7:0] reply_byte;
    logic              tx_phase;  // 0 = send preamble (0xA5), 1 = send status byte
    logic              imem_dirty;  // 1 if IMEM was modified and not yet CRC-verified

    logic              in_sync_state;
    assign in_sync_state = (state == ST_IDLE)  || (state == ST_SYNC1) ||
                           (state == ST_SYNC2) || (state == ST_SYNC3);

    assign boot_active = !in_sync_state;
    assign hold_cpu = boot_active || imem_dirty;

    // Visual LED status while bootloading (active-high; soc_top inverts for active-low LEDs):
    //   - Downloading: progress counter in upper bits + activity indicator
    //   - Halted on error (CRC/timeout after IMEM write): 6'b110011
    always_comb begin
        if (boot_active) begin
            status_led = {1'b1, bytes_rcvd[9:5]};
        end else if (imem_dirty) begin
            status_led = 6'b110011;
        end else begin
            status_led = 6'b000000;
        end
    end

    // Combinational helpers for payload word assembly & length validation
    logic [31:0] next_word;
    logic [31:0] full_len;
    logic        is_last_byte;

    always_comb begin
        case (byte_lane)
            2'd0:    next_word = {24'd0, rx_data};
            2'd1:    next_word = {16'd0, rx_data, word_buf[7:0]};
            2'd2:    next_word = {8'd0, rx_data, word_buf[15:0]};
            default: next_word = {rx_data, word_buf[23:0]};
        endcase
    end

    assign full_len     = {rx_data, payload_len[23:0]};
    assign is_last_byte = ((bytes_rcvd + 32'd1) == payload_len);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= ST_IDLE;
            payload_len <= 32'd0;
            bytes_rcvd  <= 32'd0;
            wr_addr     <= 32'd0;
            word_buf    <= 24'd0;
            byte_lane   <= 2'd0;
            crc_reg     <= 32'hFFFF_FFFF;
            rx_crc      <= 24'd0;
            timeout_cnt <= '0;
            reply_byte  <= 8'h00;
            tx_phase    <= 1'b0;
            tx_start    <= 1'b0;
            tx_data     <= 8'h00;
            imem_we     <= 1'b0;
            imem_waddr  <= 32'd0;
            imem_wdata  <= 32'd0;
            imem_dirty  <= 1'b0;
        end else begin
            // Default single-cycle pulses low
            imem_we  <= 1'b0;
            tx_start <= 1'b0;

            case (state)
                // Sliding-window sync for 4-byte magic "RVBL"
                ST_IDLE: begin
                    if (rx_valid && (rx_data == MAGIC_0)) begin
                        state <= ST_SYNC1;
                    end
                end

                ST_SYNC1: begin
                    if (rx_valid) begin
                        if (rx_data == MAGIC_1) state <= ST_SYNC2;
                        else if (rx_data == MAGIC_0) state <= ST_SYNC1;
                        else state <= ST_IDLE;
                    end
                end

                ST_SYNC2: begin
                    if (rx_valid) begin
                        if (rx_data == MAGIC_2) state <= ST_SYNC3;
                        else if (rx_data == MAGIC_0) state <= ST_SYNC1;
                        else state <= ST_IDLE;
                    end
                end

                ST_SYNC3: begin
                    if (rx_valid) begin
                        if (rx_data == MAGIC_3) begin
                            payload_len <= 32'd0;
                            bytes_rcvd  <= 32'd0;
                            wr_addr     <= 32'd0;
                            word_buf    <= 24'd0;
                            byte_lane   <= 2'd0;
                            crc_reg     <= 32'hFFFF_FFFF;
                            rx_crc      <= 24'd0;
                            timeout_cnt <= '0;
                            tx_phase    <= 1'b0;
                            state       <= ST_LEN0;
                        end else if (rx_data == MAGIC_0) begin
                            state <= ST_SYNC1;
                        end else begin
                            state <= ST_IDLE;
                        end
                    end
                end

                // Receive 32-bit little-endian payload length
                ST_LEN0: begin
                    if (rx_valid) begin
                        payload_len[7:0] <= rx_data;
                        crc_reg          <= crc32_update(crc_reg, rx_data);
                        timeout_cnt      <= '0;
                        state            <= ST_LEN1;
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                ST_LEN1: begin
                    if (rx_valid) begin
                        payload_len[15:8] <= rx_data;
                        crc_reg           <= crc32_update(crc_reg, rx_data);
                        timeout_cnt       <= '0;
                        state             <= ST_LEN2;
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                ST_LEN2: begin
                    if (rx_valid) begin
                        payload_len[23:16] <= rx_data;
                        crc_reg            <= crc32_update(crc_reg, rx_data);
                        timeout_cnt        <= '0;
                        state              <= ST_LEN3;
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                ST_LEN3: begin
                    if (rx_valid) begin
                        payload_len[31:24] <= rx_data;
                        crc_reg            <= crc32_update(crc_reg, rx_data);
                        timeout_cnt        <= '0;
                        if ((full_len == 32'd0) || (full_len > MAX_BYTES)) begin
                            reply_byte <= RSP_ERR_LEN;
                            tx_phase   <= 1'b0;
                            state      <= ST_TX_WAIT;
                        end else begin
                            imem_dirty <= 1'b1;
                            state      <= ST_PAYLOAD;
                        end
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                // Stream payload bytes into 32-bit little-endian words and write to IMEM
                ST_PAYLOAD: begin
                    if (rx_valid) begin
                        crc_reg     <= crc32_update(crc_reg, rx_data);
                        word_buf    <= next_word[23:0];
                        bytes_rcvd  <= bytes_rcvd + 32'd1;
                        timeout_cnt <= '0;

                        if ((byte_lane == 2'd3) || is_last_byte) begin
                            imem_we    <= 1'b1;
                            imem_waddr <= wr_addr;
                            imem_wdata <= next_word;
                            wr_addr    <= wr_addr + 32'd4;
                            byte_lane  <= 2'd0;
                        end else begin
                            byte_lane <= byte_lane + 2'd1;
                        end

                        if (is_last_byte) begin
                            state <= ST_CRC0;
                        end
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                // Receive 32-bit little-endian IEEE 802.3 CRC-32 trailer
                ST_CRC0: begin
                    if (rx_valid) begin
                        rx_crc[7:0] <= rx_data;
                        timeout_cnt <= '0;
                        state       <= ST_CRC1;
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                ST_CRC1: begin
                    if (rx_valid) begin
                        rx_crc[15:8] <= rx_data;
                        timeout_cnt  <= '0;
                        state        <= ST_CRC2;
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                ST_CRC2: begin
                    if (rx_valid) begin
                        rx_crc[23:16] <= rx_data;
                        timeout_cnt   <= '0;
                        state         <= ST_CRC3;
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                ST_CRC3: begin
                    if (rx_valid) begin
                        timeout_cnt <= '0;
                        tx_phase    <= 1'b0;
                        if ({rx_data, rx_crc[23:0]} == ~crc_reg) begin
                            imem_dirty <= 1'b0;
                            reply_byte <= RSP_OK;
                        end else begin
                            imem_dirty <= 1'b1;
                            reply_byte <= RSP_ERR_CRC;
                        end
                        state <= ST_TX_WAIT;
                    end else if (timeout_cnt == TO_MAX) begin
                        reply_byte <= RSP_ERR_TO;
                        tx_phase   <= 1'b0;
                        state      <= ST_TX_WAIT;
                    end else begin
                        timeout_cnt <= timeout_cnt + TO_W'(1);
                    end
                end

                // Transmit 2-byte reply: [0xA5, reply_byte]
                ST_TX_WAIT: begin
                    if (!tx_busy) begin
                        tx_start <= 1'b1;
                        tx_data  <= tx_phase ? reply_byte : RSP_PREAMBLE;
                        state    <= ST_TX_START;
                    end
                end

                ST_TX_START: begin
                    // Wait 1 cycle for uart_tx to assert tx_busy
                    state <= ST_TX_DONE;
                end

                ST_TX_DONE: begin
                    if (!tx_busy) begin
                        if (!tx_phase) begin
                            tx_phase <= 1'b1;
                            state    <= ST_TX_WAIT;
                        end else begin
                            state <= ST_IDLE;
                        end
                    end
                end

                default: begin
                    state <= ST_IDLE;
                end
            endcase
        end
    end

endmodule
