`timescale 1ns/1ps

module tb_zybo_top;
    reg clk = 0; 
    reg btn_rst = 0;
    wire [3:0] led;

    zybo_top # (.PROGRAM("tb_zybo_top.mem")) u_zybo_top(
        .i_clk(clk),
        .i_sw(4'b0000),
        .i_btn({3'b000, btn_rst}),   // BTN0 = reset
        .o_led(led)
    );

    integer n_pass = 0;
    integer n_fail = 0;

    task check;
        input cond; // 1 - passed, 0 - failed
        input [8*40-1 : 0] msg; // text from test (until 40 characters); each character has 8 bits
        begin
            if (cond === 1'b1) begin
                $display("[PASS]: t=%0t %0s", $time, msg);
                n_pass = n_pass + 1;
            end else begin
                $display("[FAIL]: t=%0t %0s <<<<<<<", $time, msg);
                n_fail = n_fail + 1;
            end
        end
    endtask

    always #4 clk = ~clk; // 125 MHz (8ns period)
    integer n_writes = 0;
    reg [3:0] exp_led = 0;
    
    always @(posedge u_zybo_top.clk_cpu) begin
        if (u_zybo_top.rst_ff2) begin
            exp_led = 0; //the program restarts after the reset
        end else if (u_zybo_top.u_soc.mem_en && !u_zybo_top.u_soc.mem_rw 
        && u_zybo_top.u_soc.u_dmem.u_gpio.i_en
        && u_zybo_top.u_soc.mem_addr[4:2] == 3'd0) begin   // escrita no registo dos LEDs
            #1; //led_r only changes after the posedge
            check( led === exp_led, "LEDs written");
            exp_led = exp_led + 1; 
            n_writes = n_writes + 1;
        end
    end

    initial begin
        wait (n_writes == 8);
        $display("Simulation finished: %0d passed, %0d failed", n_pass, n_fail);
        if (n_fail == 0) begin
            $display("All tests passed!");
        end else if (n_pass == 0)begin
            $display("All tests failed!");
        end else begin
            $display("Some tests passed, some failed!");
        end
        $finish;
    end

    initial begin //if something goes wrong the simulation will timeout after 10us
        #10000;
        $display("Simulation timeout reached: %0d passed, %0d failed", n_pass, n_fail); 
        $finish;
    end

endmodule