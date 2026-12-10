`timescale 1ns / 1ps

module debounce #(
    parameter WIDTH   = 4,
    parameter CNT_MAX = 500_000,   // 10 ms a 50 MHz
    parameter CNT_W   = 20         // 2^20 = 1 048 576 > CNT_MAX
) (
    input  wire             i_clk,
    input  wire             i_rst,   // sincrono, ativo a 1
    input  wire [WIDTH-1:0] i_in,    // entrada crua (botoes/switches)
    output wire [WIDTH-1:0] o_out    // entrada limpa e sincronizada
);
 genvar i;

    generate
        for (i=0; i<WITH; i=i+1) begin: g_bit
            (* ASYNC_REG = "TRUE" *) reg sync1 = 1'b0;
            (* ASYNC_REG = "TRUE" *) reg sync2 = 1'b0;
            reg             stable = 1'b0;                 // valor limpo
            reg [CNT_W-1:0] cnt    = {CNT_W{1'b0}};

            always @(posedge i_clk) begin
            sync1 <= i_in[i];
            sync2 <= sync1;

            if (i_rst) begin
                stable <= 1'b0;
                cnt    <= {CNT_W{1'b0}};
                end else if (sync2 == stable) begin
                cnt    <= {CNT_W{1'b0}};               // nada a mudar
                end else if (cnt == CNT_MAX - 1) begin
                stable <= sync2;                       // ficou estavel: aceita
                cnt    <= {CNT_W{1'b0}};
                end else begin
                cnt    <= cnt + 1'b1;                  // diferente: conta
                end
            end
        end 
            assign o_out[i] = stable;

    endgenerate
endmodule
