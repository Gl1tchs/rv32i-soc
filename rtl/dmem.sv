module dmem #(
    parameter int WORDS = 4096  // 4096 * 4 = 16 KB
) (
    input  logic        clk,
    input  logic        we,
    input  logic [ 3:0] wstrb,
    input  logic [31:0] addr,
    input  logic [31:0] wdata,
    output logic [31:0] rdata
);

    localparam int ADDR_W = $clog2(WORDS);
    logic [ADDR_W-1:0] word_addr;

    assign word_addr = addr[ADDR_W+1:2];

    logic [7:0] mem0[0:WORDS-1];
    logic [7:0] mem1[0:WORDS-1];
    logic [7:0] mem2[0:WORDS-1];
    logic [7:0] mem3[0:WORDS-1];

    // Synchronous write on posedge clk
    always_ff @(posedge clk) begin
        if (we) begin
            if (wstrb[0]) mem0[word_addr] <= wdata[7:0];
            if (wstrb[1]) mem1[word_addr] <= wdata[15:8];
            if (wstrb[2]) mem2[word_addr] <= wdata[23:16];
            if (wstrb[3]) mem3[word_addr] <= wdata[31:24];
        end
    end

    // Synchronous read on negedge clk for single-cycle load completion
    always_ff @(negedge clk) begin
        rdata <= {mem3[word_addr], mem2[word_addr], mem1[word_addr], mem0[word_addr]};
    end

    logic _unused_addr;
    assign _unused_addr = &{1'b0, addr[31:ADDR_W+2], addr[1:0]};

endmodule

