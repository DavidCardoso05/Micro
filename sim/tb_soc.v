`timescale 1ns / 1ps

module tb_soc;

    reg clk = 0;
    reg rst = 1;
    wire [3:0] led;

    always #10 clk = ~clk; // 50 MHz

    soc dut (.i_clk(clk), .i_rst(rst), .o_led(led));

    // ---------- expected LED sequence ----------
    reg [3:0] expected [0:3];
    integer idx = 0; // next expected value
    integer n_pass = 0;
    integer n_fail = 0;
    integer cycle = 0;

    // register copy (the register file is a Vivado IP, its contents can't be read directly)
    reg [31:0] regs [0:31];
    integer i;
    initial for (i = 0; i < 32; i = i + 1) regs[i] = 0;

    // ---------- cycle-by-cycle trace ----------
    // On every rising edge (outside reset) prints the PC, the instruction,
    // the register file write and the memory accesses.
    always @(posedge clk) begin
        if (!rst) begin
            cycle = cycle + 1;
            $display("[%0t] cycle %0d | PC=%h instr=%h", $time, cycle, dut.pc, dut.instr);
            if (dut.u_cpu.u_datapath.i_reg_write && dut.u_cpu.u_datapath.write_reg != 0)
            begin
                $display("    REG $%0d <= %h", dut.u_cpu.u_datapath.write_reg, dut.u_cpu.u_datapath.write_data);
                regs[dut.u_cpu.u_datapath.write_reg] = dut.u_cpu.u_datapath.write_data;
            end
            if (dut.mem_en && !dut.mem_rw)
                $display("    SW MEM[%h] <= %h", dut.mem_addr, dut.mem_wd);
            if (dut.mem_en && dut.mem_rw)
                $display("    LW MEM[%h] -> %h", dut.mem_addr, dut.mem_rd);
        end
    end

    // ---------- LED check ----------
    // Whenever the LEDs are written (even with the same value),
    // compares them with the next value of the expected sequence.
    always @(posedge clk) begin
        if (!rst && dut.mem_en && !dut.mem_rw && dut.led_sel && idx < 4) begin
            #1;
            if (led === expected[idx]) begin
                n_pass = n_pass + 1;
                $display("    PASS test %0d: led=%h", idx, led);
            end else begin
                n_fail = n_fail + 1;
                $display("    FAIL test %0d: led=%h expected %h", idx, led, expected[idx]);
            end
            idx = idx + 1;
        end
    end

    initial begin
        expected[0] = 4'hA; // sw to the LEDs
        expected[1] = 4'h5; // RAM: sw and lw
        expected[2] = 4'h0; // RAM[0] not corrupted
        expected[3] = 4'h3; // lw from the LEDs

        #1;
        dut.u_imem.mem[0] = 32'h20081000; // addi $t0,$0,0x1000 (LED address)
        dut.u_imem.mem[1] = 32'h2009000A; // addi $t1,$0,0xA
        dut.u_imem.mem[2] = 32'hAD090000; // sw $t1,0($t0) LED = A
        dut.u_imem.mem[3] = 32'h200A0005; // addi $t2,$0,5
        dut.u_imem.mem[4] = 32'hAC0A0010; // sw $t2,16($0) RAM[4] = 5
        dut.u_imem.mem[5] = 32'h8C0B0010; // lw $t3,16($0)
        dut.u_imem.mem[6] = 32'hAD0B0000; // sw $t3,0($t0) LED = 5
        dut.u_imem.mem[7] = 32'h8C0C0000; // lw $t4,0($0) RAM[0] (must be 0)
        dut.u_imem.mem[8] = 32'hAD0C0000; // sw $t4,0($t0) LED = 0
        dut.u_imem.mem[9] = 32'h8D0D0000; // lw $t5,0($t0) reads the LEDs (0)
        dut.u_imem.mem[10] = 32'h21AD0003; // addi $t5,$t5,3
        dut.u_imem.mem[11] = 32'hAD0D0000; // sw $t5,0($t0) LED = 3
        dut.u_imem.mem[12] = 32'h0800000C; // j 12 (end)

        repeat (3) @(posedge clk);
        #1 rst = 0;
        $display("==== reset released at t=%0t ====", $time);

        // wait for the 4 tests or a 200-cycle timeout
        wait (idx == 4 || cycle >= 200);
        @(posedge clk);

        $display("==================================");
        if (idx < 4)
            $display("TIMEOUT: only %0d of 4 LED writes", idx);
        $display("Final registers: $t0=%h $t1=%h $t2=%h $t3=%h $t4=%h $t5=%h", regs[8], regs[9], regs[10], regs[11], regs[12], regs[13]);
        $display("---- %0d passed, %0d failed ----", n_pass, n_fail);
        if (n_fail == 0 && idx == 4) $display("ALL TESTS PASSED");
        else $display("SOME TESTS FAILED");
        $finish;
    end

endmodule
