`timescale 1ns / 1ps

module zybo_top #(
    parameter PROGRAM = "program.mem"
) (
    input  wire       i_clk,       // 125 MHz, pino K17
    input  wire       i_btn_rst,   // BTN0 = reset (ativo a 1)
    output wire [3:0] o_led
);

    // VCO = 125 x 8 = 1000 MHz; CLKOUT0 = 1000 / 20 = 50 MHz
    wire clk_cpu, locked;

`ifdef SIM_BYPASS_MMCM
    assign clk_cpu = i_clk;
    assign locked  = 1'b1;
`else
    wire clkfb, clk_mmcm;

    MMCME2_BASE #(
        .BANDWIDTH        ("OPTIMIZED"),
        .CLKIN1_PERIOD    (8.000),
        .DIVCLK_DIVIDE    (1),
        .CLKFBOUT_MULT_F  (8.000),
        .CLKOUT0_DIVIDE_F (20.000)
    ) u_mmcm (
        .CLKIN1   (i_clk),
        .CLKFBIN  (clkfb),
        .CLKFBOUT (clkfb),
        .CLKOUT0  (clk_mmcm),
        .LOCKED   (locked),
        .PWRDWN   (1'b0),
        .RST      (1'b0)
    );

    BUFG u_bufg_cpu (.I(clk_mmcm), .O(clk_cpu));
`endif

    // reset: ativa a qualquer momento, liberta sincronizado com clk_cpu
    wire       arst     = i_btn_rst | ~locked;
    reg  [1:0] rst_sync = 2'b11;

    always @(posedge clk_cpu or posedge arst) begin
        if (arst) rst_sync <= 2'b11;
        else      rst_sync <= {rst_sync[0], 1'b0};
    end

    soc #(.PROGRAM(PROGRAM)) u_soc (
        .i_clk (clk_cpu),
        .i_rst (rst_sync[1]),
        .o_led (o_led)
    );

endmodule