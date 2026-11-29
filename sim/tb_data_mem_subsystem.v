`timescale 1ns/1ps

module tb_data_mem_subsystem;
    reg clk;
    reg [31:0] addr;
    reg [31:0] wd;
    reg en;
    reg rw;

    wire [31:0] rd;
    integer errors; 

    data_mem_subsystem u_data_mem_subsystem (
        .i_clk (clk),
        .i_addr (addr),
        .i_wd (wd),
        .i_en (en),
        .i_rw (rw),
        .o_rd (rd)
    );

    initial clk = 0;
    always #5 clk = ~clk;   // rising edges at 5, 15, 25, ... ns

    initial begin
        errors = 0;
        en = 0; rw = 1; addr = 32'h0; wd = 32'h0;
        #5;   // 1 ns after the first rising edge

        // ---------- 0. IP default data: an unwritten word reads 0 ----------
        en = 1; rw = 1; addr = 32'h0000_0000; #1;
        if (rd !== 32'h0000_0000) begin $display("ERROR t=%0t test 0: addr=%h rd=%h expected=00000000", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 0: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- 1. write and read the first word ----------
        en = 1; rw = 0; addr = 32'h0000_0000; wd = 32'h1111_1111; #10;   // written on the edge
        en = 1; rw = 1; addr = 32'h0000_0000; #1;
        if (rd !== 32'h1111_1111) begin $display("ERROR t=%0t test 1: addr=%h rd=%h expected=11111111", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 1: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- 2. write and read the last word ----------
        en = 1; rw = 0; addr = 32'h0000_07FC; wd = 32'h2222_2222; #10;
        en = 1; rw = 1; addr = 32'h0000_07FC; #1;
        if (rd !== 32'h2222_2222) begin $display("ERROR t=%0t test 2: addr=%h rd=%h expected=22222222", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 2: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- 3. store to MMIO (0x1000): addr[10:2] = 0, word 0 must not change ----------
        en = 1; rw = 0; addr = 32'h0000_1000; wd = 32'hDEAD_BEEF; #10;
        en = 1; rw = 1; addr = 32'h0000_0000; #1;
        if (rd !== 32'h1111_1111) begin $display("ERROR t=%0t test 3: addr=%h rd=%h expected=11111111", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 3: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- 4. store to an unmapped address (0x0800): addr[10:2] = 0 too ----------
        en = 1; rw = 0; addr = 32'h0000_0800; wd = 32'hBAD0_0800; #10;
        en = 1; rw = 1; addr = 32'h0000_0000; #1;
        if (rd !== 32'h1111_1111) begin $display("ERROR t=%0t test 4: addr=%h rd=%h expected=11111111", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 4: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- 5. loads from MMIO (Step 1) and unmapped addresses return 0 ----------
        en = 1; rw = 1; addr = 32'h0000_1000; #1;
        if (rd !== 32'h0000_0000) begin $display("ERROR t=%0t test 5a: addr=%h rd=%h expected=00000000", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 5a: addr=%h rd=%h", $time, addr, rd);
        #9;

        en = 1; rw = 1; addr = 32'h0000_0800; #1;
        if (rd !== 32'h0000_0000) begin $display("ERROR t=%0t test 5b: addr=%h rd=%h expected=00000000", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 5b: addr=%h rd=%h", $time, addr, rd);
        #9;

        en = 1; rw = 1; addr = 32'h0000_1100; #1;
        if (rd !== 32'h0000_0000) begin $display("ERROR t=%0t test 5c: addr=%h rd=%h expected=00000000", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 5c: addr=%h rd=%h", $time, addr, rd);
        #9;

        en = 1; rw = 1; addr = 32'hFFFF_FFFC; #1;   // addr[10:2] = 511: catches aliasing onto the last word
        if (rd !== 32'h0000_0000) begin $display("ERROR t=%0t test 5d: addr=%h rd=%h expected=00000000", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 5d: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- 6. en = 0: no write ----------
        en = 0; rw = 0; addr = 32'h0000_0000; wd = 32'h3333_3333; #10;
        en = 1; rw = 1; addr = 32'h0000_0000; #1;
        if (rd !== 32'h1111_1111) begin $display("ERROR t=%0t test 6: addr=%h rd=%h expected=11111111", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 6: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- 7. misaligned address: same word (load_ext picks the byte later) ----------
        en = 1; rw = 1; addr = 32'h0000_0002; #1;
        if (rd !== 32'h1111_1111) begin $display("ERROR t=%0t test 7: addr=%h rd=%h expected=11111111", $time, addr, rd); errors = errors + 1; end
        else $display("OK    t=%0t test 7: addr=%h rd=%h", $time, addr, rd);
        #9;

        // ---------- result ----------
        if (errors == 0) $display("tb_data_mem_subsystem: PASS");
        else             $display("tb_data_mem_subsystem: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule