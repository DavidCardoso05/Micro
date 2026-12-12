`timescale 1ns/1ps

module tb_data_mem_subsystem;
    reg clk;
    reg rst;
    reg [31:0] addr;
    reg [31:0] wd;
    reg en;
    reg rw;
    reg [3:0] sw;
    reg [3:0] btn;

    wire [31:0] rd;
    wire [3:0]  led;
    integer errors;

    // DB_CNT = 8 so the debounce takes a few cycles instead of 10 ms
    data_mem_subsystem #(.DB_CNT(8)) u_data_mem_subsystem (
        .i_clk (clk),
        .i_rst (rst),
        .i_addr (addr),
        .i_wd (wd),
        .i_en (en),
        .i_rw (rw),
        .i_sw (sw),
        .i_btn (btn),
        .o_led (led),
        .o_rd (rd)
    );

    initial clk = 0;
    always #5 clk = ~clk;   // rising edges at 5, 15, 25, ... ns

    // ---------- helpers ----------
    task check_rd(input [255:0] name, input [31:0] a, input [31:0] expected);
        begin
            addr = a; en = 1; rw = 1; #1;
            if (rd !== expected) begin
                $display("ERROR t=%0t %0s: addr=%h rd=%h expected=%h", $time, name, a, rd, expected);
                errors = errors + 1;
            end else
                $display("OK    t=%0t %0s: addr=%h rd=%h", $time, name, a, rd);
            #9;
        end
    endtask

    task check_led(input [255:0] name, input [3:0] expected);
        begin
            if (led !== expected) begin
                $display("ERROR t=%0t %0s: led=%b expected=%b", $time, name, led, expected);
                errors = errors + 1;
            end else
                $display("OK    t=%0t %0s: led=%b", $time, name, led);
        end
    endtask

    task write_word(input [31:0] a, input [31:0] d);
        begin
            en = 1; rw = 0; addr = a; wd = d; #10;   // written on the edge
        end
    endtask

    initial begin
        errors = 0;
        rst = 1; en = 0; rw = 1; addr = 32'h0; wd = 32'h0; sw = 4'b0000; btn = 4'b0000;
        #22;                       // a couple of edges with reset on
        rst = 0;
        #4;                        // t = 26: 1 ns after a rising edge

        // ---------- 0. after reset: RAM word reads 0, LED is off ----------
        check_rd("test 0a RAM", 32'h0000_0000, 32'h0000_0000);
        check_rd("test 0b LED", 32'h0000_1000, 32'h0000_0000);
        check_led("test 0c led pins", 4'b0000);

        // ---------- 1. write and read the first RAM word ----------
        write_word(32'h0000_0000, 32'h1111_1111);
        check_rd("test 1", 32'h0000_0000, 32'h1111_1111);

        // ---------- 2. write and read the last RAM word ----------
        write_word(32'h0000_07FC, 32'h2222_2222);
        check_rd("test 2", 32'h0000_07FC, 32'h2222_2222);

        // ---------- 3. store to the LED register (0x1000): LEDs change, RAM word 0 untouched ----------
        write_word(32'h0000_1000, 32'h0000_000A);
        check_led("test 3a led pins", 4'b1010);
        check_rd("test 3b LED readback", 32'h0000_1000, 32'h0000_000A);
        check_rd("test 3c RAM word 0 intact", 32'h0000_0000, 32'h1111_1111);

        // ---------- 4. store to an unmapped address (0x0800): nothing changes ----------
        write_word(32'h0000_0800, 32'hBAD0_0800);
        check_rd("test 4a RAM word 0 intact", 32'h0000_0000, 32'h1111_1111);
        check_led("test 4b led pins", 4'b1010);
        check_rd("test 4c unmapped read", 32'h0000_0800, 32'h0000_0000);

        // ---------- 5. other unmapped loads return 0 ----------
        check_rd("test 5a outside MMIO page", 32'h0000_1100, 32'h0000_0000);
        check_rd("test 5b top of memory", 32'hFFFF_FFFC, 32'h0000_0000);

        // ---------- 6. store to a read-only register (SW 0x1004): ignored ----------
        write_word(32'h0000_1004, 32'h0000_000F);
        check_rd("test 6a SW still 0", 32'h0000_1004, 32'h0000_0000);
        check_led("test 6b led pins", 4'b1010);

        // ---------- 7. en = 0: no write ----------
        en = 0; rw = 0; addr = 32'h0000_0000; wd = 32'h3333_3333; #10;
        check_rd("test 7a RAM no write", 32'h0000_0000, 32'h1111_1111);
        en = 0; rw = 0; addr = 32'h0000_1000; wd = 32'h0000_0005; #10;
        check_led("test 7b LED no write", 4'b1010);

        // ---------- 8. misaligned address: same RAM word ----------
        check_rd("test 8", 32'h0000_0002, 32'h1111_1111);

        // ---------- 9. switches: appear at 0x1004 only after the debounce ----------
        sw = 4'b0101; #20;                     // 2 cycles: not stable yet
        check_rd("test 9a SW too early", 32'h0000_1004, 32'h0000_0000);
        #200;                                  // 20 cycles >> 2 + DB_CNT
        check_rd("test 9b SW stable", 32'h0000_1004, 32'h0000_0005);

        // ---------- 10. buttons: same through 0x1008, independent of switches ----------
        btn = 4'b0010; #200;
        check_rd("test 10a BTN stable", 32'h0000_1008, 32'h0000_0002);
        check_rd("test 10b SW unchanged", 32'h0000_1004, 32'h0000_0005);

        // ---------- 11. a short glitch on a button is filtered ----------
        btn = 4'b1010; #20; btn = 4'b0010; #200;   // 2-cycle pulse on bit 3
        check_rd("test 11 glitch ignored", 32'h0000_1008, 32'h0000_0002);

        // ---------- 12. LED register: the switches/buttons did not touch it ----------
        check_rd("test 12 LED kept", 32'h0000_1000, 32'h0000_000A);

        // ---------- 13. reset clears the LED register ----------
        rst = 1; #20; rst = 0; #10;
        check_led("test 13a led pins after reset", 4'b0000);
        check_rd("test 13b LED readback", 32'h0000_1000, 32'h0000_0000);

        // ---------- result ----------
        if (errors == 0) $display("tb_data_mem_subsystem: PASS");
        else             $display("tb_data_mem_subsystem: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule