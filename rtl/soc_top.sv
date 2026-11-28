module soc_top #(
    parameter string HEX_FILE      = "program.hex",
    parameter string BOOTROM_HEX   = "bootrom.hex",
    parameter int    CLK_FREQ      = 27_000_000,
    parameter int    BAUD_RATE     = 115_200,
    parameter int    IMEM_WORDS    = 4096,
    parameter int    DMEM_WORDS    = 4096,
    parameter int    BOOTROM_WORDS = 512
) (
    input  logic       clk_27m,
    input  logic       btn_s1,
    input  logic       uart_rx,
    output logic       uart_tx,
    output logic [5:0] led
);

    localparam logic [31:0] RESET_ADDR = 32'h0002_0000;

    // System reset: power-on reset (4 cycles after FPGA config) + synchronized release from S1
    logic [2:0] por_cnt;
    logic       sys_rst_n;
    always_ff @(posedge clk_27m or posedge btn_s1) begin
        if (btn_s1) begin
            por_cnt   <= 3'd0;
            sys_rst_n <= 1'b0;
        end else if (por_cnt != 3'd4) begin
            por_cnt   <= por_cnt + 3'd1;
            sys_rst_n <= (por_cnt == 3'd3);
        end else begin
            sys_rst_n <= 1'b1;
        end
    end

    // UART Receiver (always active on sys_rst_n)
    logic [7:0] uart_rx_byte;
    logic       uart_rx_valid;

    uart_rx #(
        .CLK_FREQ (CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) u_uart_rx (
        .clk     (clk_27m),
        .rst_n   (sys_rst_n),
        .uart_rx (uart_rx),
        .rx_data (uart_rx_byte),
        .rx_valid(uart_rx_valid)
    );

    // CPU buses
    logic [31:0] imem_addr, imem_next_addr, imem_fetch_addr;
    logic [31:0] imem_rdata, bootrom_rdata, cpu_imem_rdata;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic [ 3:0] dmem_wstrb;
    logic        dmem_we, dmem_re;
    logic        cpu_dmem_we;
    logic        in_bootrom;

    assign in_bootrom = imem_addr[17];

    // Tiny hardware "RVBL" reset trigger: if user firmware is running (!in_bootrom)
    // and "RVBL" arrives on UART RX, reset CPU into Boot ROM and latch boot_magic_seen.
    logic [1:0] magic_state;
    logic       boot_req_rst;
    logic       boot_magic_seen;
    logic       sel_boot_status;
    logic [1:0] cpu_rst_cnt;
    logic       cpu_rst_n;

    always_ff @(posedge clk_27m or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            magic_state     <= 2'd0;
            boot_req_rst    <= 1'b0;
            boot_magic_seen <= 1'b0;
        end else begin
            boot_req_rst <= 1'b0;

            if ((cpu_rst_cnt == 2'd2) && dmem_re && sel_boot_status) begin
                boot_magic_seen <= 1'b0;
            end

            if (in_bootrom || (cpu_rst_cnt != 2'd2)) begin
                magic_state <= 2'd0;
            end else if (uart_rx_valid) begin
                case (magic_state)
                    2'd0: magic_state <= (uart_rx_byte == "R") ? 2'd1 : 2'd0;
                    2'd1: magic_state <= (uart_rx_byte == "V") ? 2'd2 :
                                         (uart_rx_byte == "R") ? 2'd1 : 2'd0;
                    2'd2: magic_state <= (uart_rx_byte == "B") ? 2'd3 :
                                         (uart_rx_byte == "R") ? 2'd1 : 2'd0;
                    2'd3: begin
                        if (uart_rx_byte == "L") begin
                            boot_req_rst    <= 1'b1;
                            boot_magic_seen <= 1'b1;
                            magic_state     <= 2'd0;
                        end else if (uart_rx_byte == "R") begin
                            magic_state <= 2'd1;
                        end else begin
                            magic_state <= 2'd0;
                        end
                    end
                endcase
            end
        end
    end

    // CPU reset: held low during system reset or UART magic reset for 2 cycles
    // so Boot ROM prefetches instruction 0 at RESET_ADDR (0x0002_0000).
    always_ff @(posedge clk_27m) begin
        if (por_cnt != 3'd4) begin
            cpu_rst_cnt <= 2'd0;
            cpu_rst_n   <= 1'b0;
        end else if (boot_req_rst) begin
            cpu_rst_cnt <= 2'd0;
            cpu_rst_n   <= 1'b0;
        end else if (cpu_rst_cnt != 2'd2) begin
            cpu_rst_cnt <= cpu_rst_cnt + 2'd1;
            cpu_rst_n   <= (cpu_rst_cnt == 2'd1);
        end else begin
            cpu_rst_n <= 1'b1;
        end
    end

    assign imem_fetch_addr = (cpu_rst_cnt != 2'd2) ? RESET_ADDR : imem_next_addr;
    assign cpu_imem_rdata  = in_bootrom ? bootrom_rdata : imem_rdata;
    assign cpu_dmem_we     = dmem_we && cpu_rst_n;

    // Address decoding
    logic sel_imem, sel_dmem, sel_bootrom;
    logic sel_uart_data, sel_uart_busy, sel_gpio, sel_timer;
    logic sel_uart_rx_data, sel_uart_rx_valid;

    assign sel_imem          = (dmem_addr[31:16] == 16'h0000);
    assign sel_dmem          = (dmem_addr[31:16] == 16'h0001);
    assign sel_bootrom       = (dmem_addr[31:16] == 16'h0002);
    assign sel_uart_data     = (dmem_addr == 32'h1000_0000);
    assign sel_uart_busy     = (dmem_addr == 32'h1000_0004);
    assign sel_gpio          = (dmem_addr == 32'h1000_0008);
    assign sel_timer         = (dmem_addr == 32'h1000_000C);
    assign sel_uart_rx_data  = (dmem_addr == 32'h1000_0010);
    assign sel_uart_rx_valid = (dmem_addr == 32'h1000_0014);
    assign sel_boot_status   = (dmem_addr == 32'h1000_0018);

    // Core
    cpu_core #(
        .RESET_ADDR(RESET_ADDR)
    ) u_core (
        .clk           (clk_27m),
        .rst_n         (cpu_rst_n),
        .imem_addr     (imem_addr),
        .imem_next_addr(imem_next_addr),
        .imem_rdata    (cpu_imem_rdata),
        .dmem_addr     (dmem_addr),
        .dmem_wdata    (dmem_wdata),
        .dmem_wstrb    (dmem_wstrb),
        .dmem_we       (dmem_we),
        .dmem_re       (dmem_re),
        .dmem_rdata    (dmem_rdata)
    );

    // Boot ROM (2 KB immutable BRAM at 0x0002_0000, runs C UART bootloader)
    logic [31:0] bootrom_drdata;

    bootrom #(
        .WORDS   (BOOTROM_WORDS),
        .HEX_FILE(BOOTROM_HEX)
    ) u_bootrom (
        .clk    (clk_27m),
        .addr   (imem_fetch_addr),
        .rdata  (bootrom_rdata),
        .d_addr (dmem_addr),
        .d_rdata(bootrom_drdata)
    );

    // Instruction Memory (Port A: Boot ROM write / CPU fetch; Port B: negedge .rodata read)
    logic [31:0] rom_rdata;

    imem #(
        .WORDS   (IMEM_WORDS),
        .HEX_FILE(HEX_FILE)
    ) u_imem (
        .clk    (clk_27m),
        .we     (cpu_dmem_we && sel_imem && in_bootrom),
        .waddr  (dmem_addr),
        .wdata  (dmem_wdata),
        .addr   (imem_fetch_addr),
        .rdata  (imem_rdata),
        .d_addr (dmem_addr),
        .d_rdata(rom_rdata)
    );

    // Data RAM
    logic [31:0] ram_rdata;

    dmem #(
        .WORDS(DMEM_WORDS)
    ) u_dmem (
        .clk  (clk_27m),
        .we   (cpu_dmem_we && sel_dmem),
        .wstrb(dmem_wstrb),
        .addr (dmem_addr),
        .wdata(dmem_wdata),
        .rdata(ram_rdata)
    );

    // UART Transmitter
    logic uart_busy;

    uart_tx #(
        .CLK_FREQ (CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) u_uart_tx (
        .clk     (clk_27m),
        .rst_n   (sys_rst_n),
        .tx_start(cpu_dmem_we && sel_uart_data),
        .tx_data (dmem_wdata[7:0]),
        .tx_busy (uart_busy),
        .uart_tx (uart_tx)
    );

    // CPU UART RX 1-byte buffer (MMIO 0x1000_0010 / 0x1000_0014)
    logic [7:0] uart_rx_buf;
    logic       uart_rx_has_data;

    always_ff @(posedge clk_27m or negedge cpu_rst_n) begin
        if (!cpu_rst_n) begin
            uart_rx_buf      <= 8'h00;
            uart_rx_has_data <= 1'b0;
        end else if (uart_rx_valid) begin
            uart_rx_buf      <= uart_rx_byte;
            uart_rx_has_data <= 1'b1;
        end else if (dmem_re && sel_uart_rx_data) begin
            uart_rx_has_data <= 1'b0;
        end
    end

    // GPIO LEDs (active-low on Tang Nano 20K)
    logic [5:0] led_reg;

    always_ff @(posedge clk_27m or negedge cpu_rst_n) begin
        if (!cpu_rst_n) begin
            led_reg <= 6'd0;
        end else if (cpu_dmem_we && sel_gpio) begin
            led_reg <= dmem_wdata[5:0];
        end
    end

    assign led = ~led_reg;

    // Free-running 32-bit cycle counter (27 MHz -> ~159s wrap)
    logic [31:0] cycle_cnt;

    always_ff @(posedge clk_27m or negedge cpu_rst_n) begin
        if (!cpu_rst_n) begin
            cycle_cnt <= 32'd0;
        end else begin
            cycle_cnt <= cycle_cnt + 32'd1;
        end
    end

    // Read-data mux back to CPU
    always_comb begin
        if (sel_uart_busy) begin
            dmem_rdata = {31'd0, uart_busy};
        end else if (sel_gpio) begin
            dmem_rdata = {26'd0, led_reg};
        end else if (sel_timer) begin
            dmem_rdata = cycle_cnt;
        end else if (sel_uart_rx_data) begin
            dmem_rdata = {24'd0, uart_rx_buf};
        end else if (sel_uart_rx_valid) begin
            dmem_rdata = {31'd0, uart_rx_has_data};
        end else if (sel_boot_status) begin
            dmem_rdata = {31'd0, boot_magic_seen};
        end else if (sel_bootrom) begin
            dmem_rdata = bootrom_drdata;
        end else if (sel_imem) begin
            dmem_rdata = rom_rdata;
        end else begin
            dmem_rdata = ram_rdata;
        end
    end

    logic _unused_sigs;
    assign _unused_sigs = &{1'b0, imem_addr[31:18], imem_addr[16:0]};

endmodule
