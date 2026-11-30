`timescale 1ns/1ps

module data_mem_subsystem(
    input wire i_clk,
    input wire [31:0] i_addr, //from ALUResult
    input wire [31:0] i_wd, //data to be written
    input wire i_en, //enables write and read
    input wire i_rw, // read -> 1; write -> 0

    output reg [31:0] o_rd //data read for the load_ext
);
    wire [31:0] ram_rd; //word read from the data RAM

    //1 if addr is in the data RAM (0x0000 - 0x07FF)
    wire dmem_sel = i_addr[31:11] == 21'b0 ?      1'b1 : 1'b0;

    //1 if addr is in the MMIO page (0x1000 - 0x10FF)
    wire mmio_sel =  i_addr[31:8] == 24'h000010 ? 1'b1 : 1'b0;

    wire ram_en = dmem_sel & i_en; //RAM only enabled for its own addresses

    //wire mmio_en = mmio_sel & i_en; //ready for the mmio registers

    data_memory u_data_memory (
        .i_clk (i_clk),
        .i_addr (i_addr),
        .i_wd (i_wd),
        .i_en (ram_en),
        .i_rw (i_rw),
        .o_rd (ram_rd)
    );

    //read MUX, not yet implemented mmio registers
    always @(*) begin
        o_rd = 32'h0; //default: unmapped address reads 0
        if (dmem_sel)
            o_rd = ram_rd ; //data RAM
        else if (mmio_sel)
            o_rd = 32'h0; //ready for the mmio
        else o_rd = 32'h0; //unmapped address
    end

endmodule