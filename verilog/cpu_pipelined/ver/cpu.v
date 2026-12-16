
module cpu (
    input clk
);

    reg  [31:0] pc;
    wire [31:0] pc_plus4;
    reg  [31:0] next_pc;

    assign pc_plus4 = pc + 32'd4;

// i mem
    wire [31:0] instruction;

    imem imem_inst (
        .a  (pc[9:2]),
        .rd (instruction)
    );

//reg selectors
    wire [4:0] rsel1;
    wire [4:0] rsel2;
    wire [4:0] rdest;

// writeback info
    wire reg_write;
    wire mem_write;
    wire mem_read;

// alu selectors
    wire [1:0] ressel;
    wire [1:0] alusel1;
    wire [1:0] alusel2;

// branching
    wire branch;
    wire jalr;
    wire jump;

// decode from alu
    wire [31:0] imm32;

// alu control
    wire alu_enable;
    wire [2:0] f3;
    wire [2:0] aluctl;
    wire [6:0] f7;
    wire alu_sra;

// for system exc
    wire system;

// pipeline registers  FD -> idex -> EX -> exmem -> MEM -> memwb -> WB
    reg [31:0] idex_pc, idex_pc_plus4, idex_r1_data, idex_r2_data, idex_imm32;
    reg [4:0] idex_rd;
    reg [1:0] idex_ressel, idex_alusel1, idex_alusel2;
    reg [2:0] idex_aluctl, idex_f3;
    reg idex_alu_enable, idex_alu_sra;
    reg idex_reg_write, idex_mem_write, idex_system;

    reg [31:0] exmem_alu_result, exmem_r2_data, exmem_pc_plus4, exmem_imm32;
    reg [4:0] exmem_rd;
    reg [1:0] exmem_ressel;
    reg [2:0] exmem_f3;
    reg exmem_reg_write, exmem_mem_write, exmem_system;

    reg [31:0] memwb_alu_result, memwb_mem_data, memwb_pc_plus4, memwb_imm32;
    reg [4:0] memwb_rd;
    reg [1:0] memwb_ressel;
    reg memwb_reg_write, memwb_system;

// decode assingnent
    decode decode_inst (
        .instruction (instruction),

        .rsel1       (rsel1),
        .rsel2       (rsel2),
        .rdest       (rdest),

        .reg_write   (reg_write),

        .mem_write   (mem_write),
        .mem_read    (mem_read),

        .ressel      (ressel),

        .alusel1     (alusel1),
        .alusel2     (alusel2),

        .branch      (branch),
        .jalr        (jalr),
        .jump        (jump),

        .imm32       (imm32),

        .alu_enable  (alu_enable),
        .f3          (f3),
        .aluctl      (aluctl),
        .f7          (f7),
        .alu_sra     (alu_sra),

        .system      (system)
    );


// register outputs
    wire [31:0] r1_data;
    wire [31:0] r2_data;

    wire [31:0] write_data;

    cpu_reg regfile (
        .clk (clk),

        .a1  (rsel1),
        .a2  (rsel2),
        .a3  (memwb_rd),

        .wd  (write_data),
        .we  (memwb_reg_write),

        .d1  (r1_data),
        .d2  (r2_data)
    );


// Alu muxes
    wire [31:0] alu_a;
    wire [31:0] alu_b;

    assign alu_a =
        (idex_alusel1 == 2'b01) ? idex_r1_data :
        (idex_alusel1 == 2'b10) ? idex_pc      :
        (idex_alusel1 == 2'b11) ? idex_pc_plus4 :
        32'b0;

    assign alu_b =
        (idex_alusel2 == 2'b01) ? idex_r2_data :
        (idex_alusel2 == 2'b10) ? idex_imm32   :
        32'b0;

    wire [31:0] alu_result;
    wire alu_trap;

// alu assignment
    alu alu_inst (
        .a       (alu_a),
        .b       (alu_b),
        .aluctl  (idex_aluctl),
        .alu_sra (idex_alu_sra),
        .result  (alu_result),
        .alu     (idex_alu_enable),
        .trap    (alu_trap)
    );

// branch comparator assignment
    wire branch_result;

    comparator comparator_inst (
        .r1     (r1_data),
        .r2     (r2_data),
        .f3     (f3),
        .result (branch_result)
    );

// memory assignment
    wire [31:0] mem_data;

    dmem dmem_inst (
        .clk (clk),
        .we  (exmem_mem_write),
        .a   (exmem_alu_result),
        .wd  (exmem_r2_data),
        .f3  (exmem_f3),
        .rd  (mem_data)
    );


// writeback assignment
    reg [31:0] write_data_mux;
    assign write_data = write_data_mux;

    always @(*) begin
        case (memwb_ressel)
            2'b00: write_data_mux = memwb_alu_result;
            2'b01: write_data_mux = memwb_mem_data;
            2'b10: write_data_mux = memwb_pc_plus4;
            2'b11: write_data_mux = memwb_imm32;

            default: write_data_mux = 32'b0;
        endcase
    end


// jump targets (the alu is in EX now, so branches get their own adders)
    wire [31:0] pc_target   = pc + imm32;
    wire [31:0] jalr_target = r1_data + imm32;

// hazard unit
    wire stall;

    hazard_unit hazard_inst (
        .fd_rs1        (rsel1),
        .fd_rs2        (rsel2),
        .ex_rd         (idex_rd),
        .ex_reg_write  (idex_reg_write),
        .mem_rd        (exmem_rd),
        .mem_reg_write (exmem_reg_write),
        .stall         (stall)
    );

// branch selecting
    always @(*) begin
        if (stall || system)
            next_pc = pc;
        else if (jump && jalr)
            next_pc = {jalr_target[31:1], 1'b0};
        else if (jump)
            next_pc = pc_target;
        else if (branch && branch_result)
            next_pc = pc_target;
        else
            next_pc = pc_plus4;
    end

    initial begin
        pc = 32'b0;

        idex_reg_write  = 1'b0;
        idex_mem_write  = 1'b0;
        idex_system     = 1'b0;
        exmem_reg_write = 1'b0;
        exmem_mem_write = 1'b0;
        exmem_system    = 1'b0;
        memwb_reg_write = 1'b0;
        memwb_system    = 1'b0;
    end

// pc updating
    always @(posedge clk) begin
        pc <= next_pc;
    end

// FD -> EX on stall = no write
    always @(posedge clk) begin
        idex_pc         <= pc;
        idex_pc_plus4   <= pc_plus4;
        idex_r1_data    <= r1_data;
        idex_r2_data    <= r2_data;
        idex_imm32      <= imm32;
        idex_rd         <= rdest;
        idex_ressel     <= ressel;
        idex_alusel1    <= alusel1;
        idex_alusel2    <= alusel2;
        idex_aluctl     <= aluctl;
        idex_f3         <= f3;
        idex_alu_enable <= alu_enable;
        idex_alu_sra    <= alu_sra;
        idex_reg_write  <= stall ? 1'b0 : reg_write;
        idex_mem_write  <= stall ? 1'b0 : mem_write;
        idex_system     <= stall ? 1'b0 : system;
    end

// EX -> MEM
    always @(posedge clk) begin
        exmem_alu_result <= alu_result;
        exmem_r2_data    <= idex_r2_data;
        exmem_pc_plus4   <= idex_pc_plus4;
        exmem_imm32      <= idex_imm32;
        exmem_rd         <= idex_rd;
        exmem_ressel     <= idex_ressel;
        exmem_f3         <= idex_f3;
        exmem_reg_write  <= idex_reg_write;
        exmem_mem_write  <= idex_mem_write;
        exmem_system     <= idex_system;
    end

// MEM -> WB
    always @(posedge clk) begin
        memwb_alu_result <= exmem_alu_result;
        memwb_mem_data   <= mem_data;
        memwb_pc_plus4   <= exmem_pc_plus4;
        memwb_imm32      <= exmem_imm32;
        memwb_rd         <= exmem_rd;
        memwb_ressel     <= exmem_ressel;
        memwb_reg_write  <= exmem_reg_write;
        memwb_system     <= exmem_system;
    end

endmodule
