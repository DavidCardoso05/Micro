`timescale 1ns/1ps

module data_mem_subsystem #(
    parameter DB_CNT = 500_000            // ciclos do debounce (10 ms a 50 MHz)
) (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire [31:0] i_addr,            // from ALUResult
    input  wire [31:0] i_wd,              // data to be written
    input  wire        i_en,              // enables write and read
    input  wire        i_rw,              // read -> 1; write -> 0

    input  wire [3:0]  i_sw,              // switches (pins, asynchronous)
    input  wire [3:0]  i_btn,             // buttons  (pins, asynchronous)
    output wire [3:0]  o_led,             // LEDs (from the GPIO)

    output reg  [31:0] o_rd               // data read for the load_ext
);

    wire [31:0] ram_rd;                   // word read from the data RAM
    wire [31:0] gpio_rd;                  // word read from the GPIO

    // 1 if addr is in the data RAM (0x0000 - 0x07FF)
    wire dmem_sel = (i_addr[31:11] == 21'b0);

    // 1 if addr is in the MMIO page (0x1000 - 0x10FF)
    wire mmio_sel = (i_addr[31:8] == 24'h000010);

    wire ram_en  = dmem_sel & i_en;       // RAM only enabled for its own addresses
    wire mmio_en = mmio_sel & i_en;       // GPIO only enabled for the MMIO page

    // ---------- data RAM ----------
    data_memory u_data_memory (
        .i_clk  (i_clk),
        .i_addr (i_addr),
        .i_wd   (i_wd),
        .i_en   (ram_en),
        .i_rw   (i_rw),
        .o_rd   (ram_rd)
    );

    // ---------- debounce of the physical inputs ----------
    wire [3:0] sw_clean, btn_clean;

    debounce #(.WIDTH(4), .CNT_MAX(DB_CNT)) u_debounce_sw (
        .i_clk (i_clk), .i_rst (i_rst), .i_in (i_sw),  .o_out (sw_clean)
    );

    debounce #(.WIDTH(4), .CNT_MAX(DB_CNT)) u_debounce_btn (
        .i_clk (i_clk), .i_rst (i_rst), .i_in (i_btn), .o_out (btn_clean)
    );

    // ---------- GPIO (LEDs, switches, buttons) ----------
    gpio u_gpio (
        .i_clk  (i_clk),
        .i_rst  (i_rst),
        .i_en   (mmio_en),
        .i_rw   (i_rw),
        .i_addr (i_addr),
        .i_wd   (i_wd),
        .i_sw   (sw_clean),
        .i_btn  (btn_clean),
        .o_led  (o_led),
        .o_rd   (gpio_rd)
    );

    // ---------- read MUX ----------
    always @(*) begin
        o_rd = 32'h0;                     // default: unmapped address reads 0
        if (dmem_sel)
            o_rd = ram_rd;                // data RAM
        else if (mmio_sel)
            o_rd = gpio_rd;               // GPIO registers
    end

endmodule