`timescale 1ns / 1ps

module irq_ctrl (
    input wire i_clk, // 50MHz clock
    input wire i_rst, // active reset at 1
    input wire i_en, // enable for the interrupt controller (irq_en from data_mem_subsystem)
    input wire i_rw, // read -> 1; write -> 0
    input wire [1:0] i_addr, // word inside the irq_ctrl window 0x1010-0x101F (addr[3:2])
    input wire [31:0] i_wd, // data to be written (ReadData2)
    input wire [3:0] i_src, // interrupt sources: debounced buttons from the GPIO (bit 0 = 0)

    output reg [31:0] o_rd, // data read
    output wire o_irq, // interrupt request to the CPU
    output wire [1:0] o_irq_id // vector number to the CPU
);

    //register word index inside the irq_ctrl window
    localparam A_IE = 2'd0; //0x1010 RW
    localparam A_PEND = 2'd1; //0x1014 Read/W1C (write 1 to clear)

    //active sources: only BTN1 for now (irq_id 1, vector 0x08)
    //to add BTN2 and BTN3: SRC_MASK = 4'b1110 and a priority encoder for o_irq_id
    localparam SRC_MASK = 4'b0010;
    localparam IRQ_ID = 2'd1;

    wire wr = i_en & ~i_rw; //write strobe
    wire ie_we = wr & (i_addr == A_IE); //write to IRQ_IE
    wire pend_w1c = wr & (i_addr == A_PEND); //write 1 to clear IRQ_PEND

    //rising edge detector
    reg [3:0] src_prev_r;

    always @(posedge i_clk) begin
        if (i_rst)
            src_prev_r <= 4'b0;
        else
            src_prev_r <= i_src;
    end

    wire [3:0] rise = i_src & ~src_prev_r & SRC_MASK; //1 for one cycle when a source goes 0 -> 1

    //interrupt enable register
    reg [3:0] ie_r;

    always @(posedge i_clk) begin
        if (i_rst)
            ie_r <= 4'b0;
        else if (ie_we)
            ie_r <= i_wd[3:0] & SRC_MASK; //only the active sources can be enabled
    end

    //pending register: set by an edge (even with IE = 0), cleared by writing 1
    //an edge in the same cycle as the W1C wins (the bit stays 1)
    reg [3:0] pend_r;
    wire [3:0] clr = pend_w1c ? i_wd[3:0] : 4'b0;

    always @(posedge i_clk) begin
        if (i_rst)
            pend_r <= 4'b0;
        else
            pend_r <= (pend_r & ~clr) | rise;
    end

    //READ MUX (no read side effects)
    always @(*) begin
        case (i_addr)
            A_IE: o_rd = {28'b0, ie_r}; //lw of 0x1010
            A_PEND: o_rd = {28'b0, pend_r}; //lw of 0x1014
            default: o_rd = 32'b0; //0x1018, 0x101C reserved
        endcase
    end

    assign o_irq = |(pend_r & ie_r); //request from registers only
    assign o_irq_id = IRQ_ID; //one source: no priority encoder yet

endmodule