`timescale 1ns / 1ps

module gpio #(
    parameter DEBOUNCE_CNT = 500_000 //10 ms at 50MHz
)(
    input wire i_clk, // 50MHz clock
    input wire i_rst, // active reset at 1
    input wire i_en, // enable for the GPIO (gpio_en from data_mem_subsystem)
    input wire i_rw, // read -> 1; write -> 0
    input wire [1:0] i_addr, // word inside the GPIO window 0x1000-0x100F (addr[3:2])
    input wire [31:0] i_wd, // data to be written (ReadData2)
    input wire [3:0] i_sw, // switches (SW0..SW3)
    input wire [3:0] i_btn, // buttons (BTN0..BTN3)

    output reg [31:0] o_rd, // data read
    output wire [3:0] o_led, // board LEDs (LD0..LD3)
    output wire [3:0] o_btn_db // debounced buttons to irq_ctrl (bit 0 = 0, BTN0 is reset)
);

    //register word index inside the GPIO window
    localparam A_LED = 2'd0; //0x1000 RW
    localparam A_SW  = 2'd1; //0x1004 Read only
    localparam A_BTN = 2'd2; //0x1008 Read only
                             //0x100C reserved (reads 0)

    wire [1:0] word = i_addr;
    wire wr = i_en & ~i_rw; //write strobe

    wire [3:0] sw_db; //clean switches
    wire [3:1] btn_db; //clean buttons (BTN0 is reset)

    // debounce module
    debounce #(.WIDTH(4), .CNT_MAX(DEBOUNCE_CNT)) u_db_sw (
        .i_clk (i_clk),
        .i_rst (i_rst),
        .i_in (i_sw),
        .o_out (sw_db)
    );

    debounce #(.WIDTH(3), .CNT_MAX(DEBOUNCE_CNT)) u_db_btn (
        .i_clk (i_clk),
        .i_rst (i_rst),
        .i_in (i_btn[3:1]),
        .o_out (btn_db)
    );

    wire [3:0] btn = {btn_db, 1'b0}; //BTN0 is reset, not used for interrupts

    //LEDs register
    reg [3:0] led_r;

    always @(posedge i_clk) begin
        if (i_rst)
            led_r <= 4'b0;
        else if (wr && word == A_LED)
            led_r <= i_wd[3:0]; //write to the LEDs
    end

    //READ MUX (no read side effects)
    always @(*) begin
        case (word)
            A_LED: o_rd = {28'b0, led_r}; //lw of 0x1000
            A_SW:  o_rd = {28'b0, sw_db}; //lw of 0x1004
            A_BTN: o_rd = {28'b0, btn}; //lw of 0x1008
            default: o_rd = 32'b0; //0x100C reserved
        endcase
    end

    assign o_led = led_r; //connect the LEDs to the register
    assign o_btn_db = btn; //interrupt sources for irq_ctrl

endmodule
