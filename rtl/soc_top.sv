module soc_top #(
    parameter string HEX_FILE   = "program.hex",
    parameter int    CLK_FREQ   = 27_000_000,
    parameter int    BAUD_RATE  = 115_200,
    parameter int    IMEM_WORDS = 4096,
    parameter int    DMEM_WORDS = 4096
) (
    input  logic       clk_27m,
    input  logic       btn_s1,
    output logic       uart_tx,
    output logic [5:0] led
);

    // Power-on reset (4 cycles after FPGA config) + synchronized release from active-high S1 button
    logic [2:0] por_cnt;
    logic       rst_n;
    always_ff @(posedge clk_27m or posedge btn_s1) begin
        if (btn_s1) begin
            por_cnt <= 3'd0;
            rst_n   <= 1'b0;
        end else if (por_cnt != 3'd4) begin
            por_cnt <= por_cnt + 3'd1;
            rst_n   <= (por_cnt == 3'd3);
        end else begin
            rst_n <= 1'b1;
        end
    end

    // CPU buses
    logic [31:0] imem_addr, imem_next_addr, imem_fetch_addr, imem_rdata;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic [ 3:0] dmem_wstrb;
    logic        dmem_we, dmem_re;

    assign imem_fetch_addr = (por_cnt != 3'd4) ? 32'h0000_0000 : imem_next_addr;

    // Address decoding
    logic sel_imem, sel_dmem, sel_uart_data, sel_uart_busy, sel_gpio, sel_timer;

    assign sel_imem      = (dmem_addr[31:16] == 16'h0000);
    assign sel_dmem      = (dmem_addr[31:16] == 16'h0001);
    assign sel_uart_data = (dmem_addr == 32'h1000_0000);
    assign sel_uart_busy = (dmem_addr == 32'h1000_0004);
    assign sel_gpio      = (dmem_addr == 32'h1000_0008);
    assign sel_timer     = (dmem_addr == 32'h1000_000C);

    // Core
    cpu_core #(
        .RESET_ADDR(32'h0000_0000)
    ) u_core (
        .clk           (clk_27m),
        .rst_n         (rst_n),
        .imem_addr     (imem_addr),
        .imem_next_addr(imem_next_addr),
        .imem_rdata    (imem_rdata),
        .dmem_addr     (dmem_addr),
        .dmem_wdata    (dmem_wdata),
        .dmem_wstrb    (dmem_wstrb),
        .dmem_we       (dmem_we),
        .dmem_re       (dmem_re),
        .dmem_rdata    (dmem_rdata)
    );

    // Instruction ROM (Port A: posedge instruction fetch; Port B: negedge .rodata read)
    logic [31:0] rom_rdata;

    imem #(
        .WORDS   (IMEM_WORDS),
        .HEX_FILE(HEX_FILE)
    ) u_imem (
        .clk    (clk_27m),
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
        .we   (dmem_we && sel_dmem),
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
        .rst_n   (rst_n),
        .tx_start(dmem_we && sel_uart_data),
        .tx_data (dmem_wdata[7:0]),
        .tx_busy (uart_busy),
        .uart_tx (uart_tx)
    );

    // GPIO LEDs (active-low on Tang Nano 20K)
    logic [5:0] led_reg;

    always_ff @(posedge clk_27m or negedge rst_n) begin
        if (!rst_n) begin
            led_reg <= 6'd0;
        end else if (dmem_we && sel_gpio) begin
            led_reg <= dmem_wdata[5:0];
        end
    end

    assign led = ~led_reg;

    // Free-running 32-bit cycle counter (27 MHz -> ~159s wrap)
    logic [31:0] cycle_cnt;

    always_ff @(posedge clk_27m or negedge rst_n) begin
        if (!rst_n) begin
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
        end else if (sel_imem) begin
            dmem_rdata = rom_rdata;
        end else begin
            dmem_rdata = ram_rdata;
        end
    end

    logic _unused_sigs;
    assign _unused_sigs = &{1'b0, dmem_re, imem_addr};

endmodule
