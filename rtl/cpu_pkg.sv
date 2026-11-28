package cpu_pkg;

    // RV32I Base Opcodes (inst[6:0])
    typedef enum logic [6:0] {
        OP_LUI    = 7'b0110111,
        OP_AUIPC  = 7'b0010111,
        OP_JAL    = 7'b1101111,
        OP_JALR   = 7'b1100111,
        OP_BRANCH = 7'b1100011,
        OP_LOAD   = 7'b0000011,
        OP_STORE  = 7'b0100011,
        OP_IMM    = 7'b0010011,
        OP_REG    = 7'b0110011,
        OP_FENCE  = 7'b0001111,
        OP_SYSTEM = 7'b1110011,
        OP_CUSTOM0 = 7'b0001011
    } opcode_e;

    typedef enum logic [4:0] {
        ALU_ADD    = 5'd0,
        ALU_SUB    = 5'd1,
        ALU_SLL    = 5'd2,
        ALU_SLT    = 5'd3,
        ALU_SLTU   = 5'd4,
        ALU_XOR    = 5'd5,
        ALU_SRL    = 5'd6,
        ALU_SRA    = 5'd7,
        ALU_OR     = 5'd8,
        ALU_AND    = 5'd9,
        ALU_VDOT4  = 5'd10,
        ALU_VDOT4U = 5'd11,
        ALU_VADD4  = 5'd12,
        ALU_MUL    = 5'd13,
        ALU_MULH   = 5'd14,
        ALU_MULHSU = 5'd15,
        ALU_MULHU  = 5'd16
    } alu_op_e;

    // Selects ALU Operand A
    typedef enum logic [1:0] {
        ALU_A_RS1  = 2'b00,  // Normal register rs1
        ALU_A_PC   = 2'b01,  // Current PC (for AUIPC)
        ALU_A_ZERO = 2'b10   // Constant 0 (for LUI: 0 + imm)
    } alu_a_sel_e;

    // Selects what data gets written back to rd in regfile
    typedef enum logic [1:0] {
        WB_ALU = 2'b00,  // ALU result
        WB_MEM = 2'b01,  // Data loaded from DMEM (lw/lh/lb)
        WB_PC4 = 2'b10,  // PC + 4 return address (for JAL / JALR)
        WB_DIV = 2'b11
    } wb_sel_e;

    // funct3 encodings for OP_REG and OP_IMM
    typedef enum logic [2:0] {
        F3_ADD_SUB = 3'b000,
        F3_SLL     = 3'b001,
        F3_SLT     = 3'b010,
        F3_SLTU    = 3'b011,
        F3_XOR     = 3'b100,
        F3_SR      = 3'b101,
        F3_OR      = 3'b110,
        F3_AND     = 3'b111
    } funct3_alu_e;

    // funct3 encodings for OP_BRANCH
    typedef enum logic [2:0] {
        F3_BEQ  = 3'b000,
        F3_BNE  = 3'b001,
        F3_BLT  = 3'b100,
        F3_BGE  = 3'b101,
        F3_BLTU = 3'b110,
        F3_BGEU = 3'b111
    } funct3_branch_e;

    // funct3 encodings for OP_LOAD
    typedef enum logic [2:0] {
        F3_LB  = 3'b000,
        F3_LH  = 3'b001,
        F3_LW  = 3'b010,
        F3_LBU = 3'b100,
        F3_LHU = 3'b101
    } funct3_load_e;

    // funct3 encodings for OP_STORE
    typedef enum logic [2:0] {
        F3_SB = 3'b000,
        F3_SH = 3'b001,
        F3_SW = 3'b010
    } funct3_store_e;

    typedef enum logic [2:0] {
        F3_VDOT4  = 3'b000,
        F3_VDOT4U = 3'b001,
        F3_VADD4  = 3'b010
    } funct3_v4_e;


    typedef enum logic [6:0] {
        F7_NORMAL = 7'b0000000, // ADD, SLL, SLT, SLTU, XOR, SRL, OR, AND
        F7_ALT    = 7'b0100000, // SUB, SRA
        F7_MULDIV = 7'b0000001  // MUL, MULH, MULHSU, MULHU
    } funct7_op_reg_e;

endpackage

