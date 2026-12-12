`timescale 1ns / 1ps

module gpio #(
    parameter DEBOUNCE_CNT = 500_000 //10 ms at 50MHz
)(
    input wire i_clk, // 50MHz clock
    input wire i_rst, // active reset at 1
    input wire i_en, // enable for the GPIO (mmio_en from data_mem_subsystem)
    input wire i_rw, // read -> 1; write -> 0 (mmio_rw from data_mem_subsystem)
    input wire [7:0] i_addr, // offset address inside the mmio registers
    input wire [31:0] i_wd, // data to be written (from ALUResult)
    input wire [3:0] i_sw, // switches (SW0..SW3)
    input wire [3:0] i_btn, // buttons (BTN0..BTN3)

    output wire o_irq, // interrupt request to the CPU
    output reg [31:0] o_rd, // data read 
    output wire [3:0] o_led // board LEDs (LD0..LD3)
);

    //register word index [7:2], the last two are 00
    localparam A_LED = 6'd0; //0x1000 RW
    localparam A_SW  = 6'd1; //0x1004 Read only
    localparam A_BTN = 6'd2; //0x1008 Read only
    localparam A_IE  = 6'd3; //0x100C RW
    localparam A_IS  = 6'd4; //0x1010 Read/W1c (write 1 ot clear)

    wire [5:0] word = i_addr[7:2]; 
    wire wr = i_en & ~i_rw; //write strobe

    wire [3:0] sw_db; //clean switches
    wire [3:1] btn_db; //clean buttons (BTN0 is reset)

    // deboouce module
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
    //rising edge detector for the buttons
    reg [3:0] btn_prev_r;

    always @(posedge i_clk) begin
        if (i_rst) begin
            btn_prev_r <= 4'b0;
        end else begin
            btn_prev_r <= btn;
        end
    end

    wire [3:0] btn_rise = btn & ~btn_prev_r; //1 if the button was pressed in this clock cycle

    //Registers
    reg [3:0] led_r; //LEDs register
    reg [3:0] ie_r; //interrupt enable register
    reg [3:0] is_r; //interrupt state register

    always @(posedge i_clk) begin
        if (i_rst) begin
            led_r <= 4'b0;
            ie_r <= 4'b0;
            is_r <= 4'b0;
        end else begin
            if (wr && word == A_LED)
                led_r <= i_wd[3:0]; //write to the LEDs
            if (wr && word == A_IE)
                ie_r <= i_wd[3:0] & 4'b1110; //write to the interrupt enable register
            if (wr && word == A_IS)
                is_r <= (is_r & ~i_wd[3:0]) | btn_rise; //write 1 to clear the interrupt state register
            else
                is_r <= is_r | btn_rise; // interrupt state stays the same
        end
    end

    //READ MUX
    always @(*) begin
        case (word)
            A_LED: o_rd = {28'b0, led_r}; //lw of of 0x1000
            A_SW:  o_rd = {28'b0, sw_db}; //lw of of 0x1004
            A_BTN: o_rd = {28'b0, btn}; //lw of of 0x1008
            A_IE:  o_rd = {28'b0, ie_r}; //lw of of 0x100C
            A_IS:  o_rd = {28'b0, is_r}; //lw of of 0x1010
            default: o_rd = 32'b0; //reserved
        endcase
    end

    assign o_led = led_r; //connect the LEDs to the register
    assign o_irq = |(is_r & ie_r); //one vector, no priority

endmodule


