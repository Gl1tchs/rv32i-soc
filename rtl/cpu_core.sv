module cpu_core
    import cpu_pkg::*;
#(
    parameter logic [31:0] RESET_ADDR = 32'h0000_0000
) (
    input logic clk,
    input logic rst_n,

    output logic [31:0] imem_addr,
    output logic [31:0] imem_next_addr,
    input  logic [31:0] imem_rdata,

    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0] dmem_wstrb,
    output logic dmem_we,
    output logic dmem_re,
    input logic [31:0] dmem_rdata
);
    logic [31:0] pc, next_pc, pc_plus4, pc_target;
    logic        branch_taken;

    logic [31:0] inst;
    logic [31:0] imm;
    logic [4:0] rs1, rs2, rd;
    logic       [ 2:0] funct3;

    // Decoder -> div_unit wires
    logic              is_div;
    logic              div_signed;
    logic              div_rem;
    logic       [31:0] div_result;
    logic              div_stall;

    logic              we_regfile;

    alu_a_sel_e        alu_a_sel;
    logic              alu_b_sel;
    alu_op_e           alu_op;
    wb_sel_e           wb_sel;
    logic              reg_write;
    logic              mem_write;
    logic              mem_read;
    logic              branch;
    logic              jump;
    logic              jalr;

    logic [31:0] rdata1, rdata2, wb_data;
    logic [31:0] alu_a, alu_b, alu_result;
    logic        alu_zero;

    logic [ 1:0] byte_off;
    logic [31:0] load_data;

    // Program counter logic
    assign pc_plus4       = pc + 32'd4;
    assign pc_target      = pc + imm;
    assign imem_addr      = pc;
    assign imem_next_addr = next_pc;

    always_comb begin
        if (div_stall) begin
            next_pc = pc;
        end else if (jalr) begin
            next_pc = alu_result & ~32'd1;
        end else if (jump || (branch && branch_taken)) begin
            next_pc = pc_target;
        end else begin
            next_pc = pc_plus4;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= RESET_ADDR;
        end else if (!div_stall) begin
            pc <= next_pc;
        end
    end

    // Instruction decode & imm gen
    assign inst = imem_rdata;

    decoder u_decoder (
        .inst      (inst),
        .rs1       (rs1),
        .rs2       (rs2),
        .rd        (rd),
        .funct3    (funct3),
        .alu_a_sel (alu_a_sel),
        .alu_b_sel (alu_b_sel),
        .alu_op    (alu_op),
        .wb_sel    (wb_sel),
        .reg_write (reg_write),
        .mem_write (mem_write),
        .mem_read  (mem_read),
        .branch    (branch),
        .jump      (jump),
        .jalr      (jalr),
        .is_div    (is_div),
        .div_signed(div_signed),
        .div_rem   (div_rem)
    );

    // Division
    div_unit u_div_unit (
        .clk(clk),
        .rst_n(rst_n),
        .start(is_div),
        .is_signed(div_signed),
        .is_rem(div_rem),
        .a(rdata1),
        .b(rdata2),
        .result(div_result),
        .stall(div_stall)
    );

    imm_gen u_imm_gen (
        .inst(inst),
        .imm (imm)
    );

    // Register file
    assign we_regfile = reg_write && !div_stall;

    regfile u_regfile (
        .clk   (clk),
        .we    (we_regfile),
        .waddr (rd),
        .wdata (wb_data),
        .raddr1(rs1),
        .rdata1(rdata1),
        .raddr2(rs2),
        .rdata2(rdata2)
    );

    // ALU Operand muxes & execution
    always_comb begin
        case (alu_a_sel)
            ALU_A_RS1: alu_a = rdata1;
            ALU_A_PC: alu_a = pc;
            ALU_A_ZERO: alu_a = 32'd0;
            default: alu_a = rdata1;
        endcase
    end

    assign alu_b = alu_b_sel ? imm : rdata2;

    alu u_alu (
        .a     (alu_a),
        .b     (alu_b),
        .op    (alu_op),
        .result(alu_result),
        .zero  (alu_zero)
    );

    // branches
    always_comb begin
        case (funct3_branch_e'(funct3))
            F3_BEQ:  branch_taken = alu_zero;
            F3_BNE:  branch_taken = !alu_zero;
            F3_BLT:  branch_taken = alu_result[0];
            F3_BGE:  branch_taken = !alu_result[0];
            F3_BLTU: branch_taken = alu_result[0];
            F3_BGEU: branch_taken = !alu_result[0];
            default: branch_taken = 1'b0;
        endcase
    end

    // data memory store alignment & load sign/zero extension
    assign dmem_addr = alu_result;
    assign dmem_we   = mem_write && !div_stall;
    assign dmem_re   = mem_read && !div_stall;
    assign byte_off  = alu_result[1:0];

    // Store byte-lane alignment & write-strobe generation (sb, sh, sw)
    always_comb begin
        dmem_wdata = rdata2;
        dmem_wstrb = 4'b0000;
        if (mem_write) begin
            case (funct3_store_e'(funct3))
                F3_SB: begin
                    dmem_wdata = {4{rdata2[7:0]}};
                    dmem_wstrb = 4'b0001 << byte_off;
                end
                F3_SH: begin
                    dmem_wdata = {2{rdata2[15:0]}};
                    dmem_wstrb = 4'b0011 << byte_off;
                end
                F3_SW: begin
                    dmem_wdata = rdata2;
                    dmem_wstrb = 4'b1111;
                end
                default: begin
                    dmem_wstrb = 4'b0000;
                end
            endcase
        end
    end

    // Load byte/halfword extraction & sign/zero extension (lb, lh, lw, lbu, lhu)
    always_comb begin
        logic [15:0] shifted;
        shifted = 16'(dmem_rdata >> {byte_off, 3'b000});
        case (funct3_load_e'(funct3))
            F3_LB:   load_data = {{24{shifted[7]}}, shifted[7:0]};
            F3_LH:   load_data = {{16{shifted[15]}}, shifted[15:0]};
            F3_LW:   load_data = dmem_rdata;
            F3_LBU:  load_data = {24'd0, shifted[7:0]};
            F3_LHU:  load_data = {16'd0, shifted[15:0]};
            default: load_data = dmem_rdata;
        endcase
    end

    // Write-Back Multiplexer
    always_comb begin
        case (wb_sel)
            WB_ALU:  wb_data = alu_result;
            WB_MEM:  wb_data = load_data;
            WB_PC4:  wb_data = pc_plus4;
            WB_DIV:  wb_data = div_result;
            default: wb_data = alu_result;
        endcase
    end
endmodule
