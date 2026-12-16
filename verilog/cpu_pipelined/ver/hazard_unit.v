
// stall FD while an instruction in EX or MEM writes to accessed reg
module hazard_unit (
    input [4:0] fd_rs1,
    input [4:0] fd_rs2,

    input [4:0] ex_rd,
    input ex_reg_write,

    input [4:0] mem_rd,
    input mem_reg_write,

    output stall
);

    wire ex_writes  = ex_reg_write  && (ex_rd  != 5'd0);
    wire mem_writes = mem_reg_write && (mem_rd != 5'd0);

    assign stall = (ex_writes  && (ex_rd  == fd_rs1 || ex_rd  == fd_rs2)) ||
                   (mem_writes && (mem_rd == fd_rs1 || mem_rd == fd_rs2));

endmodule
