module bootrom #(
    parameter int    WORDS    = 512,  // 512 * 4 = 2 KB
    parameter string HEX_FILE = "bootrom.hex"
) (
    input  logic        clk,
    // Port A: synchronous instruction fetch on posedge clk
    input  logic [31:0] addr,
    output logic [31:0] rdata,
    // Port B: synchronous .rodata read on negedge clk
    input  logic [31:0] d_addr,
    output logic [31:0] d_rdata
);

    localparam int ADDR_W = $clog2(WORDS);

    logic [31:0] mem[0:WORDS-1];

    initial begin
`ifndef SYNTHESIS
        for (int i = 0; i < WORDS; i++) begin
            mem[i] = 32'h0000_0013;  // NOP
        end
`endif
        if (HEX_FILE != "") begin
            $readmemh(HEX_FILE, mem);
        end
    end

    always_ff @(posedge clk) begin
        rdata <= mem[addr[ADDR_W+1:2]];
    end

    always_ff @(negedge clk) begin
        d_rdata <= mem[d_addr[ADDR_W+1:2]];
    end

    logic _unused_addr;
    assign _unused_addr = &{
        1'b0,
        addr[31:ADDR_W+2], addr[1:0],
        d_addr[31:ADDR_W+2], d_addr[1:0]
    };

endmodule
