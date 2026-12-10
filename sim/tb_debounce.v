`timescale 1ns / 1ps
module tb_debounce;

    localparam CNT_MAX = 8;

    reg        clk = 0;
    reg        rst = 1;
    reg  [3:0] in  = 4'b0000;
    wire [3:0] out;

    debounce #(.WIDTH(4), .CNT_MAX(CNT_MAX), .CNT_W(4)) dut (
        .i_clk(clk), .i_rst(rst), .i_in(in), .o_out(out)
    );

    always #10 clk = ~clk;                 // 50 MHz

    integer n_pass = 0;
    integer n_fail = 0;

    task check;
        input        cond;                 // 1 - pass, 0 - faIL
        input [8*40-1:0] msg;              // 40 chars max
        begin
            if (cond === 1'b1) begin
                $display("[PASS]: t=%0t %0s", $time, msg);
                n_pass = n_pass + 1;
            end else begin
                $display("[FAIL]: t=%0t %0s  (out=%b) <<<<<<<", $time, msg, out);
                n_fail = n_fail + 1;
            end
        end
    endtask

    task wait_cycles;
        input integer n;
        integer k;
        begin
            for (k = 0; k < n; k = k + 1) @(posedge clk);
            #1;
        end
    endtask

    initial begin
        // 1. reset
        wait_cycles(3);
        rst = 0;
        wait_cycles(2);
        check(out === 4'b0000, "reset: saida a 0");

        // 2. ressaltos no bit 0 (cada pulso dura menos de CNT_MAX ciclos)
        in[0] = 1; wait_cycles(2);
        in[0] = 0; wait_cycles(1);
        in[0] = 1; wait_cycles(3);
        in[0] = 0; wait_cycles(2);
        in[0] = 1; wait_cycles(1);
        in[0] = 0; wait_cycles(CNT_MAX + 6);
        check(out === 4'b0000, "ressaltos nao passam");

        // 3. entrada estavel: nao muda logo, mas acaba por mudar
        in[0] = 1;
        wait_cycles(3);
        check(out[0] === 1'b0, "ainda nao mudou apos 3 ciclos");
        wait_cycles(CNT_MAX + 4);
        check(out[0] === 1'b1, "estavel chega a saida");

        // 4. ressalto ao libertar: pulsos a 0 curtos nao derrubam a saida
        in[0] = 0; wait_cycles(2);
        in[0] = 1; wait_cycles(2);
        in[0] = 0; wait_cycles(3);
        in[0] = 1; wait_cycles(CNT_MAX + 4);
        check(out[0] === 1'b1, "ressalto na libertacao ignorado");

        // 5. libertacao estavel
        in[0] = 0;
        wait_cycles(CNT_MAX + 6);
        check(out[0] === 1'b0, "libertacao estavel -> 0");

        // 6. bits independentes
        in = 4'b0100;
        wait_cycles(CNT_MAX + 6);
        check(out === 4'b0100, "so o bit 2 sobe");
        in = 4'b1100;
        wait_cycles(CNT_MAX + 6);
        check(out === 4'b1100, "bit 3 sobe, bit 2 mantem-se");
        in = 4'b1000;
        wait_cycles(CNT_MAX + 6);
        check(out === 4'b1000, "bit 2 desce, bit 3 mantem-se");

        // 7. reset limpa a saida mesmo com a entrada premida
        rst = 1; wait_cycles(1);
        rst = 0;
        check(out === 4'b0000, "reset limpa a saida");
        wait_cycles(CNT_MAX + 6);
        check(out === 4'b1000, "depois do reset volta a estabilizar");

        // 8. mudanca da entrada fora do flanco do clock
        #3 in = 4'b1001;
        wait_cycles(CNT_MAX + 6);
        check(out === 4'b1001, "entrada assincrona (fora do flanco)");

        $display("---- %0d passed, %0d failed ----", n_pass, n_fail);
        if (n_fail == 0) $display("ALL TESTS PASSED");
        else             $display("SOME TESTS FAILED");
        $finish;
    end

    initial begin
        #100000;
        $display("TIMEOUT");
        $finish;
    end

endmodule