`timescale 1ns / 1ps

module soc #(
    parameter PROGRAM = "program.mem",
    parameter DB_CNT  = 500_000           // debounce: 10 ms a 50 MHz
) (
    input  wire       i_clk,
    input  wire       i_rst,     // synchronous with i_clk, active high
    input  wire [3:0] i_sw,      // switches
    input  wire [3:0] i_btn,     // buttons
    output wire [3:0] o_led
);

    // ---------- CPU ----------
    wire [31:0] pc, instr;
    wire [31:0] mem_addr, mem_wd, mem_rd;
    wire        mem_en, mem_rw;          // mem_rw: 1 = read, 0 = write
    wire        irq;                     // interrupt request (irq_ctrl -> CPU)
    wire [1:0]  irq_id;                  // vector number (irq_ctrl -> CPU)

    cpu u_cpu (
        .i_clk      (i_clk),
        .i_rst      (i_rst),
        .i_instr    (instr),
        .i_mem_rd   (mem_rd),
        .i_irq      (irq),
        .i_irq_id   (irq_id),
        .o_pc       (pc),
        .o_mem_addr (mem_addr),
        .o_mem_wd   (mem_wd),
        .o_mem_en   (mem_en),
        .o_mem_rw   (mem_rw)
    );

    // ---------- instruction memory ----------
    instruction_memory #(.INIT_FILE(PROGRAM)) u_imem (
        .i_addr  (pc),
        .o_instr (instr)
    );

    // data memory subsystem (RAM + GPIO + irq_ctrl + read MUX) ----------
    data_mem_subsystem #(.DB_CNT(DB_CNT)) u_dmem (
        .i_clk  (i_clk),
        .i_rst  (i_rst),
        .i_addr (mem_addr),
        .i_wd   (mem_wd),
        .i_en   (mem_en),
        .i_rw   (mem_rw),
        .i_sw   (i_sw),
        .i_btn  (i_btn),
        .o_led  (o_led),
        .o_irq    (irq),
        .o_irq_id (irq_id),
        .o_rd   (mem_rd)
    );

endmodule