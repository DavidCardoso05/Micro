`timescale 1ns / 1ps

module soc #(
    parameter PROGRAM = "program.mem"
) (
    input  wire       i_clk,
    input  wire       i_rst,     // sincrono com i_clk, ativo a 1
    output wire [3:0] o_led
);

    // ---------- CPU ----------
    wire [31:0] pc, instr;
    wire [31:0] mem_addr, mem_wd, mem_rd;
    wire        mem_en, mem_rw;          // mem_rw: 1 = leitura, 0 = escrita

    cpu u_cpu (
        .i_clk      (i_clk),
        .i_rst      (i_rst),
        .i_instr    (instr),
        .i_mem_rd   (mem_rd),
        .i_irq      (1'b0),
        .i_irq_id   (2'd0),
        .o_pc       (pc),
        .o_mem_addr (mem_addr),
        .o_mem_wd   (mem_wd),
        .o_mem_en   (mem_en),
        .o_mem_rw   (mem_rw)
    );

    // ---------- memoria de instrucoes ----------
    instruction_memory #(.INIT_FILE(PROGRAM)) u_imem (
        .i_addr  (pc),
        .o_instr (instr)
    );

    // ---------- descodificacao de enderecos ----------
    wire ram_sel = (mem_addr[31:11] == 21'd0);
    wire led_sel = (mem_addr[31:2]  == 30'h0000_0400);   // 0x0000_1000

    // ---------- memoria de dados (so recebe acessos ao seu intervalo) ----------
    wire [31:0] ram_rd;
    data_mem_subsystem u_dmem (
        .i_clk  (i_clk),
        .i_addr (mem_addr),
        .i_wd   (mem_wd),
        .i_en   (mem_en & ram_sel),
        .i_rw   (mem_rw),
        .o_rd   (ram_rd)
    );

    // ---------- registo dos LEDs ----------
    reg [3:0] led_r;

    always @(posedge i_clk) begin
        if (i_rst)
            led_r <= 4'b0000;
        else if (mem_en & ~mem_rw & led_sel)
            led_r <= mem_wd[3:0];
    end

    assign o_led = led_r;

    // ---------- leitura de volta para o CPU ----------
    assign mem_rd = led_sel ? {28'd0, led_r} : (ram_sel ? ram_rd : 32'd0);

endmodule