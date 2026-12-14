`timescale 1ns/1ps

module data_mem_subsystem #(
    parameter DB_CNT = 500_000            // debounce cycles (10 ms at 50 MHz)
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

    output wire        o_irq,             // interrupt request to the CPU (from irq_ctrl)
    output wire [1:0]  o_irq_id,          // vector number to the CPU (from irq_ctrl)

    output reg  [31:0] o_rd               // data read for the load_ext
);

    wire [31:0] ram_rd;                   // word read from the data RAM
    wire [31:0] gpio_rd;                  // word read from the GPIO
    wire [31:0] irq_rd;                   // word read from the interrupt controller
    wire [3:0]  btn_db;                   // debounced buttons, GPIO -> irq_ctrl (bit 0 = 0)

    // 1 if addr is in the data RAM (0x0000 - 0x07FF)
    wire dmem_sel = (i_addr[31:11] == 21'b0);

    // 1 if addr is in the MMIO page (0x1000 - 0x10FF)
    wire mmio_sel = (i_addr[31:8] == 24'h000010);

    // blocks inside the MMIO page, chosen by addr[7:4]
    wire gpio_sel = mmio_sel & (i_addr[7:4] == 4'h0);   // 0x1000 - 0x100F
    wire irq_sel  = mmio_sel & (i_addr[7:4] == 4'h1);   // 0x1010 - 0x101F
                                                        // 0x1020 - 0x10FF reserved (reads 0)

    wire ram_en  = dmem_sel & i_en;       // RAM only enabled for its own addresses
    wire gpio_en = gpio_sel & i_en;       // GPIO only enabled for its own addresses
    wire irq_en  = irq_sel  & i_en;       // irq_ctrl only enabled for its own addresses

    // ---------- data RAM ----------
    data_memory u_data_memory (
        .i_clk  (i_clk),
        .i_addr (i_addr),
        .i_wd   (i_wd),
        .i_en   (ram_en),
        .i_rw   (i_rw),
        .o_rd   (ram_rd)
    );

    // ---------- GPIO (LEDs, switches, buttons) ----------
    gpio #(.DEBOUNCE_CNT(DB_CNT)) u_gpio (
        .i_clk    (i_clk),
        .i_rst    (i_rst),
        .i_en     (gpio_en),
        .i_rw     (i_rw),
        .i_addr   (i_addr[3:2]),
        .i_wd     (i_wd),
        .i_sw     (i_sw), // raw pins
        .i_btn    (i_btn), // raw pins
        .o_rd     (gpio_rd),
        .o_led    (o_led),
        .o_btn_db (btn_db)
    );

    // ---------- interrupt controller ----------
    irq_ctrl u_irq_ctrl (
        .i_clk    (i_clk),
        .i_rst    (i_rst),
        .i_en     (irq_en),
        .i_rw     (i_rw),
        .i_addr   (i_addr[3:2]),
        .i_wd     (i_wd),
        .i_src    (btn_db),
        .o_rd     (irq_rd),
        .o_irq    (o_irq),
        .o_irq_id (o_irq_id)
    );

    // ---------- read MUX ----------
    always @(*) begin
        o_rd = 32'h0; // default: unmapped or reserved address reads 0
        if (dmem_sel)
            o_rd = ram_rd; // data RAM
        else if (gpio_sel)
            o_rd = gpio_rd; // GPIO registers
        else if (irq_sel)
            o_rd = irq_rd; // interrupt controller registers
    end

endmodule
