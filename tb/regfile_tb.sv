module regfile_tb;

    logic clk, we;
    logic [4:0] waddr, raddr1, raddr2;
    logic [31:0] wdata, rdata1, rdata2;
`ifdef RUN_ALL_TB
    logic tb_done = 1'b0;
`endif

    regfile dut (.*);

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;  // 10ns period
    end

    // Helper task: write a register cleanly on one clock cycle
    task automatic write_reg(input logic [4:0] addr, input logic [31:0] data,
                             input logic enable = 1'b1);
        @(negedge clk);
        we    = enable;
        waddr = addr;
        wdata = data;

        @(posedge clk);
        #1;  // Let flip-flops settle after rising edge
        we = 1'b0;
    endtask

    initial begin
`ifndef RUN_ALL_TB
        $dumpfile("regfile_tb.vcd");
        $dumpvars(0, regfile_tb);
`endif

        we = 1'b0;
        waddr = 5'd3;
        wdata = 32'd0;
        raddr1 = 5'd0;
        raddr2 = 5'd0;

        write_reg(5'd4, 32'hDEAD_BEEF);
        raddr1 = 5'd4;
        #1;

        assert (rdata1 === 32'hDEAD_BEEF)
        else $fatal(1, "FAIL [regfile]: x4 expected 0xDEAD_BEEF, got 0x%08h", rdata1);


        write_reg(5'd7, 32'hFFFF_FFFF);
        raddr2 = 5'd7;
        #1;

        assert (rdata2 === 32'hFFFF_FFFF)
        else $fatal(1, "FAIL [regfile]: x7 expected 0xFFFF_FFFF, got 0x%08h", rdata2);

        write_reg(5'd0, 32'hDEAD_BEEF);
        raddr1 = 5'd0;
        #1;

        assert (rdata1 === 32'h0000_0000)
        else $fatal(1, "FAIL [regfile]: x0 expected 0x0000_0000, got 0x%08h", rdata1);

        $display("PASS: All regfile tests passed.");
`ifdef RUN_ALL_TB
        tb_done = 1'b1;
`else
        $finish;
`endif
    end

endmodule
