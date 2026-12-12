`timescale 1ns / 1ps

module zybo_top #(
    parameter PROGRAM = "program.mem",
    parameter DB_CNT  = 500_000 // debounce: 10 ms a 50 MHz
) (
    input wire i_clk, // 125 MHz, pino K17
    input wire [3:0] i_sw, // SW0..SW3
    input wire [3:0] i_btn, // BTN0..BTN3 (BTN0 tambem e o reset)
    output wire [3:0] o_led // LD0..LD3
);

    // ---------- fios internos ----------
    wire clkfb; // feedback da MMCM (CLKFBOUT -> CLKFBIN)
    wire clk_mmcm; // saida da MMCM, entra no BUFG
    wire clk_cpu; // clock de 50 MHz do CPU (saida do BUFG)
    wire locked; // 1 quando a MMCM esta estavel

    // ---------- MMCM: 125 MHz -> 50 MHz ----------
    // VCO = 125 * 8 / 1 = 1000 MHz (tem de estar entre 600 e 1200)
    // CLKOUT0 = 1000 / 20 = 50 MHz
    MMCME2_BASE #(
        .CLKIN1_PERIOD (8.000), // entrada de 125 MHz
        .DIVCLK_DIVIDE (1), // D
        .CLKFBOUT_MULT_F (8.000), // M
        .CLKOUT0_DIVIDE_F (20.000) // O
    ) u_mmcm (
        .CLKIN1 (i_clk),
        .CLKFBOUT (clkfb),
        .CLKFBIN (clkfb),
        .CLKOUT0 (clk_mmcm),
        .LOCKED (locked),
        .RST (1'b0), // nunca reinicia: o oscilador da placa e fixo
        .PWRDWN (1'b0) // sempre ligada
    );

    // ---------- BUFG: clock para a rede global ----------
    BUFG u_bufg_cpu (
        .I (clk_mmcm),
        .O (clk_cpu)
    );

    // ---------- sincronizador de reset ----------
    wire arst = i_btn[0] | ~locked; // BTN0 = reset, ativo a 1

    // 2 flip-flops em cadeia: o 1.o pode ficar metaestavel, o 2.o sai limpo
    // CPU arranca em reset logo apos configurar a FPGA
    reg rst_ff1 = 1'b1;
    reg rst_ff2 = 1'b1;

    always @(posedge clk_cpu) begin
        rst_ff1 <= arst;
        rst_ff2 <= rst_ff1;
    end

    // ---------- sistema: CPU + memorias + LEDs ----------
    // BTN0 so serve de reset: o software ve os botoes 1..3 (bit 0 fica a 0)
    soc #(.PROGRAM(PROGRAM), .DB_CNT(DB_CNT)) u_soc (
        .i_clk (clk_cpu),
        .i_rst (rst_ff2),
        .i_sw  (i_sw),
        .i_btn ({i_btn[3:1], 1'b0}),
        .o_led (o_led)
    );

endmodule