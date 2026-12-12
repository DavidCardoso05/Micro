`timescale 1ns / 1ps

// Testbench do SoC (self-checking). O programa e escrito na IMEM pelo proprio
// testbench e o resultado le-se nos LEDs:
//
//   1. sw  0xA  -> LEDs                      : LED = A
//   2. sw/lw na RAM (0x10), escreve o lido   : LED = 5   (RAM guarda e devolve)
//   3. lw da RAM[0] e escreve nos LEDs       : LED = 0   (o sw aos LEDs nao
//                                                         corrompeu a RAM)
//   4. lw dos LEDs, +3, sw                   : LED = 3   (leitura dos LEDs ok)
//   5. espera que os switches != 0, copia-os : LED = switches (com debounce)
//   6. espera que os botoes != 0, copia-os   : LED = botoes   (com debounce)
// Os switches e os botoes sao ligados com ressaltos: o debounce nao pode deixar
// passar valores intermedios para os LEDs.
// Imprime "ALL TESTS PASSED" ou "SOME TESTS FAILED".
module tb_soc;

    reg        clk = 0;
    reg        rst = 1;
    reg  [3:0] sw  = 4'b0000;
    reg  [3:0] btn = 4'b0000;
    wire [3:0] led;

    always #10 clk = ~clk;                       // 50 MHz

    soc #(.DB_CNT(8)) dut (                      // debounce curto para simular
        .i_clk(clk), .i_rst(rst), .i_sw(sw), .i_btn(btn), .o_led(led)
    );

    integer n_fail = 0;
    integer n_pass = 0;

    task expect_led;
        input [3:0] esperado;
        input [8*40-1:0] nome;
        integer t;
        begin
            t = 0;
            while (led !== esperado && t < 300) begin
                @(posedge clk); #1; t = t + 1;
            end
            if (led === esperado) begin
                n_pass = n_pass + 1;  $display("PASS  %0s  led=%h", nome, led);
            end else begin
                n_fail = n_fail + 1;  $display("FAIL  %0s  led=%h esperado %h", nome, led, esperado);
            end
        end
    endtask

    // espera n ciclos e verifica que os LEDs nao mudaram
    task hold_led;
        input [3:0] esperado;
        input integer n;
        input [8*40-1:0] nome;
        integer k;
        reg ok;
        begin
            ok = 1;
            for (k = 0; k < n; k = k + 1) begin
                @(posedge clk); #1;
                if (led !== esperado) ok = 0;
            end
            if (ok) begin n_pass = n_pass + 1; $display("PASS  %0s  led=%h", nome, led); end
            else    begin n_fail = n_fail + 1; $display("FAIL  %0s  led=%h", nome, led); end
        end
    endtask

    initial begin
        #1;
        dut.u_imem.mem[0]  = 32'h20081000;   // addi $t0,$0,0x1000   (base do GPIO)
        dut.u_imem.mem[1]  = 32'h2009000A;   // addi $t1,$0,0xA
        dut.u_imem.mem[2]  = 32'hAD090000;   // sw   $t1,0($t0)      LED = A
        dut.u_imem.mem[3]  = 32'h200A0005;   // addi $t2,$0,5
        dut.u_imem.mem[4]  = 32'hAC0A0010;   // sw   $t2,16($0)      RAM[4] = 5
        dut.u_imem.mem[5]  = 32'h8C0B0010;   // lw   $t3,16($0)
        dut.u_imem.mem[6]  = 32'hAD0B0000;   // sw   $t3,0($t0)      LED = 5
        dut.u_imem.mem[7]  = 32'h8C0C0000;   // lw   $t4,0($0)       RAM[0] (deve ser 0)
        dut.u_imem.mem[8]  = 32'hAD0C0000;   // sw   $t4,0($t0)      LED = 0
        dut.u_imem.mem[9]  = 32'h8D0D0000;   // lw   $t5,0($t0)      le os LEDs (0)
        dut.u_imem.mem[10] = 32'h21AD0003;   // addi $t5,$t5,3
        dut.u_imem.mem[11] = 32'hAD0D0000;   // sw   $t5,0($t0)      LED = 3
        dut.u_imem.mem[12] = 32'h8D0E0004;   // lw   $t6,4($t0)      le os switches
        dut.u_imem.mem[13] = 32'h11C0FFFE;   // beq  $t6,$0,-2       espera switches != 0
        dut.u_imem.mem[14] = 32'hAD0E0000;   // sw   $t6,0($t0)      LED = switches
        dut.u_imem.mem[15] = 32'h8D0F0008;   // lw   $t7,8($t0)      le os botoes
        dut.u_imem.mem[16] = 32'h11E0FFFE;   // beq  $t7,$0,-2       espera botoes != 0
        dut.u_imem.mem[17] = 32'hAD0F0000;   // sw   $t7,0($t0)      LED = botoes
        dut.u_imem.mem[18] = 32'h08000012;   // j 18 (fim)

        repeat (3) @(posedge clk);
        #1 rst = 0;

        expect_led(4'hA, "sw para os LEDs");
        expect_led(4'h5, "RAM: sw e lw");
        expect_led(4'h0, "RAM[0] nao corrompida");
        expect_led(4'h3, "lw dos LEDs");

        // switches com ressaltos: pulsos de 3 ciclos (< DB_CNT = 8) e depois estavel
        // (todos os bits ressaltam juntos, para assentarem no mesmo ciclo)
        @(negedge clk); sw = 4'b1010;  repeat (3) @(negedge clk);
        sw = 4'b0000;                  repeat (3) @(negedge clk);
        sw = 4'b1010;                  repeat (3) @(negedge clk);
        sw = 4'b0000;                  repeat (3) @(negedge clk);
        sw = 4'b1010;
        hold_led(4'h3, 5, "ressaltos nos switches ignorados");
        expect_led(4'hA, "switches -> LEDs (debounce)");

        // botoes com ressaltos
        @(negedge clk); btn = 4'b0110; repeat (3) @(negedge clk);
        btn = 4'b0000;                 repeat (3) @(negedge clk);
        btn = 4'b0110;                 repeat (3) @(negedge clk);
        btn = 4'b0000;                 repeat (3) @(negedge clk);
        btn = 4'b0110;
        hold_led(4'hA, 5, "ressaltos nos botoes ignorados");
        expect_led(4'h6, "botoes -> LEDs (debounce)");

        $display("---- %0d passed, %0d failed ----", n_pass, n_fail);
        if (n_fail == 0) $display("ALL TESTS PASSED");
        else             $display("SOME TESTS FAILED");
        $finish;
    end

endmodule