`timescale 1ns / 1ps

// Self-checking testbench for the single-cycle MIPS CPU.
// One test program runs from instruction memory and stores its results in
// data memory. At the end each result is compared with the expected value.
//
// VERBOSE = 1: one line per test
// VERBOSE = 0: only failures and one summary line per group
// TRACE   = 1: also prints PC and instruction every cycle

module tb_cpu_display;

    parameter VERBOSE = 1;
    parameter TRACE   = 0;

    // inputs
    reg clk;
    reg rst;

    reg [31:0] instr;
    reg [31:0] mem_rd;

    reg irq;
    reg [1:0] irq_id;

    // outputs
    wire [31:0] pc;
    wire [31:0] mem_addr;
    wire [31:0] mem_wd;

    wire mem_en;
    wire mem_rw;

    cpu uut (
        .i_clk(clk),
        .i_rst(rst),

        .i_instr(instr),
        .i_mem_rd(mem_rd),

        .i_irq(irq),
        .i_irq_id(irq_id),

        .o_pc(pc),

        .o_mem_addr(mem_addr),
        .o_mem_wd(mem_wd),
        .o_mem_en(mem_en),
        .o_mem_rw(mem_rw)
    );

    // clock, edges at 5, 15, 25 ns ...
    initial clk = 0;
    always #5 clk = ~clk;

    // memories
    reg [31:0] imem [0:255];
    reg [31:0] dmem [0:63];

    integer i;

    // instruction memory, asynchronous read
    always @(*) begin
        instr = imem[pc[9:2]];
    end

    // data memory, synchronous write
    always @(posedge clk) begin
        if (!rst && mem_en && !mem_rw)
            dmem[mem_addr[7:2]] <= mem_wd;
    end

    // data memory, asynchronous read
    always @(*) begin
        if (mem_en && mem_rw)
            mem_rd = dmem[mem_addr[7:2]];
        else
            mem_rd = 32'b0;
    end

    // ---------------------------------------------------------------
    // checks
    // ok[idx] is only there so the result shows up in the waveform
    // ---------------------------------------------------------------

    reg [63:0] ok;
    integer    errors;
    integer    passed;
    integer    g_pass;
    integer    g_total;
    reg [8*30-1:0] g_name;

    task group_start;
        input [8*30-1:0] name;
        begin
            g_name  = name;
            g_pass  = 0;
            g_total = 0;
            if (VERBOSE)
                $display("--- %0s ---", name);
        end
    endtask

    task group_end;
        begin
            $display("  %0s: %0d/%0d passed", g_name, g_pass, g_total);
            if (VERBOSE)
                $display("");
        end
    endtask

    task chk;
        input integer      idx;
        input [31:0]       expected;
        input [8*30-1:0]   name;
        begin
            g_total = g_total + 1;
            ok[idx] = (dmem[idx] === expected);
            if (dmem[idx] === expected) begin
                passed = passed + 1;
                g_pass = g_pass + 1;
                if (VERBOSE)
                    $display("  [PASS] dmem[%2d]  exp=%h  got=%h   %0s",
                             idx, expected, dmem[idx], name);
            end else begin
                errors = errors + 1;
                $display("  [FAIL] dmem[%2d]  exp=%h  got=%h   %0s  <<<<",
                         idx, expected, dmem[idx], name);
            end
        end
    endtask

    // per-cycle trace
    always @(posedge clk) begin
        if (TRACE && !rst)
            $display("  [TRACE] t=%0t  PC=%h  instr=%h", $time, pc, instr);
    end

    // ---------------------------------------------------------------
    // interrupt monitor
    // pc_before is the PC of the instruction executing at the clock edge.
    // If the PC is on a vector 1 ns later, the interrupt was taken and
    // pc_before is the address saved in EPC.
    // ---------------------------------------------------------------

    reg [31:0] pc_before;

    always @(posedge clk) begin
        pc_before = pc;
        #1;
        if (!rst && (pc == 32'h00000004 || pc == 32'h00000008 ||
                     pc == 32'h0000000C || pc == 32'h00000010))
            $display("  [IRQ ] t=%0t  vector %0d taken, EPC=%h",
                     $time, (pc - 32'h4) >> 2, pc_before);
    end

    // ---------------------------------------------------------------
    // test program
    // ---------------------------------------------------------------

    initial begin

        $timeformat(-9, 0, " ns", 0);

        $display("");
        $display("tb_cpu_display: single-cycle MIPS CPU");
        $display("======================================");

        for (i = 0; i < 256; i = i + 1)
            imem[i] = 32'h00000000;

        for (i = 0; i < 64; i = i + 1)
            dmem[i] = 32'h00000000;

        ok     = 64'b0;
        errors = 0;
        passed = 0;

        // data for the lb/lw tests at byte address 0xF0 (dmem[60])
        // bytes, little-endian: 01 7F FF 80
        dmem[60] = 32'h80FF7F01;

        imem[0] = 32'h08000010;  // 0x000  j 0x40
        imem[1] = 32'h08000096;  // 0x004  j 0x258
        imem[2] = 32'h0800009D;  // 0x008  j 0x274
        imem[3] = 32'h080000A5;  // 0x00C  j 0x294
        imem[4] = 32'h080000AC;  // 0x010  j 0x2B0
        imem[16] = 32'h2008000A;  // 0x040  addi $t0, $zero, 10
        imem[17] = 32'h20090003;  // 0x044  addi $t1, $zero, 3
        imem[18] = 32'h01095020;  // 0x048  add $t2, $t0, $t1
        imem[19] = 32'hAC0A0000;  // 0x04C  sw $t2, 0($zero)
        imem[20] = 32'h01095822;  // 0x050  sub $t3, $t0, $t1
        imem[21] = 32'hAC0B0004;  // 0x054  sw $t3, 4($zero)
        imem[22] = 32'h01096024;  // 0x058  and $t4, $t0, $t1
        imem[23] = 32'hAC0C0008;  // 0x05C  sw $t4, 8($zero)
        imem[24] = 32'h01096825;  // 0x060  or $t5, $t0, $t1
        imem[25] = 32'hAC0D000C;  // 0x064  sw $t5, 12($zero)
        imem[26] = 32'h01097026;  // 0x068  xor $t6, $t0, $t1
        imem[27] = 32'hAC0E0010;  // 0x06C  sw $t6, 16($zero)
        imem[28] = 32'h01097827;  // 0x070  nor $t7, $t0, $t1
        imem[29] = 32'hAC0F0014;  // 0x074  sw $t7, 20($zero)
        imem[30] = 32'h0128802A;  // 0x078  slt $s0, $t1, $t0
        imem[31] = 32'hAC100018;  // 0x07C  sw $s0, 24($zero)
        imem[32] = 32'h0109882A;  // 0x080  slt $s1, $t0, $t1
        imem[33] = 32'hAC11001C;  // 0x084  sw $s1, 28($zero)
        imem[34] = 32'h2018FFFF;  // 0x088  addi $t8, $zero, -1
        imem[35] = 32'h0308902A;  // 0x08C  slt $s2, $t8, $t0
        imem[36] = 32'hAC120020;  // 0x090  sw $s2, 32($zero)
        imem[37] = 32'h0118902A;  // 0x094  slt $s2, $t0, $t8
        imem[38] = 32'hAC120024;  // 0x098  sw $s2, 36($zero)
        imem[39] = 32'h00099880;  // 0x09C  sll $s3, $t1, 2
        imem[40] = 32'hAC130028;  // 0x0A0  sw $s3, 40($zero)
        imem[41] = 32'h0008A042;  // 0x0A4  srl $s4, $t0, 1
        imem[42] = 32'hAC14002C;  // 0x0A8  sw $s4, 44($zero)
        imem[43] = 32'h0018A102;  // 0x0AC  srl $s4, $t8, 4
        imem[44] = 32'hAC140030;  // 0x0B0  sw $s4, 48($zero)
        imem[45] = 32'h391500FF;  // 0x0B4  xori $s5, $t0, 0xFF
        imem[46] = 32'hAC150034;  // 0x0B8  sw $s5, 52($zero)
        imem[47] = 32'h3915FFFF;  // 0x0BC  xori $s5, $t0, 0xFFFF
        imem[48] = 32'hAC150038;  // 0x0C0  sw $s5, 56($zero)
        imem[49] = 32'h3C161234;  // 0x0C4  lui $s6, 0x1234
        imem[50] = 32'hAC16003C;  // 0x0C8  sw $s6, 60($zero)
        imem[51] = 32'h2117FFEC;  // 0x0CC  addi $s7, $t0, -20
        imem[52] = 32'hAC170040;  // 0x0D0  sw $s7, 64($zero)
        imem[53] = 32'h20000005;  // 0x0D4  addi $zero, $zero, 5
        imem[54] = 32'hAC000044;  // 0x0D8  sw $zero, 68($zero)
        imem[55] = 32'h200400F0;  // 0x0DC  addi $a0, $zero, 240
        imem[56] = 32'h80820000;  // 0x0E0  lb $v0, 0($a0)
        imem[57] = 32'hAC020048;  // 0x0E4  sw $v0, 72($zero)
        imem[58] = 32'h80820001;  // 0x0E8  lb $v0, 1($a0)
        imem[59] = 32'hAC02004C;  // 0x0EC  sw $v0, 76($zero)
        imem[60] = 32'h80820002;  // 0x0F0  lb $v0, 2($a0)
        imem[61] = 32'hAC020050;  // 0x0F4  sw $v0, 80($zero)
        imem[62] = 32'h80820003;  // 0x0F8  lb $v0, 3($a0)
        imem[63] = 32'hAC020054;  // 0x0FC  sw $v0, 84($zero)
        imem[64] = 32'h8C830000;  // 0x100  lw $v1, 0($a0)
        imem[65] = 32'hAC030058;  // 0x104  sw $v1, 88($zero)
        imem[66] = 32'h8C030000;  // 0x108  lw $v1, 0($zero)
        imem[67] = 32'hAC03005C;  // 0x10C  sw $v1, 92($zero)
        imem[68] = 32'h20180000;  // 0x110  addi $t8, $zero, 0
        imem[69] = 32'h11090001;  // 0x114  beq $t0, $t1, 0x11C
        imem[70] = 32'h23180001;  // 0x118  addi $t8, $t8, 1
        imem[71] = 32'hAC180060;  // 0x11C  sw $t8, 96($zero)
        imem[72] = 32'h20180000;  // 0x120  addi $t8, $zero, 0
        imem[73] = 32'h11080001;  // 0x124  beq $t0, $t0, 0x12C
        imem[74] = 32'h20180066;  // 0x128  addi $t8, $zero, 102
        imem[75] = 32'hAC180064;  // 0x12C  sw $t8, 100($zero)
        imem[76] = 32'h20180000;  // 0x130  addi $t8, $zero, 0
        imem[77] = 32'h20190003;  // 0x134  addi $t9, $zero, 3
        imem[78] = 32'h23180002;  // 0x138  addi $t8, $t8, 2
        imem[79] = 32'h2339FFFF;  // 0x13C  addi $t9, $t9, -1
        imem[80] = 32'h1720FFFD;  // 0x140  bne $t9, $zero, 0x138
        imem[81] = 32'hAC180068;  // 0x144  sw $t8, 104($zero)
        imem[82] = 32'h20180000;  // 0x148  addi $t8, $zero, 0
        imem[83] = 32'h15090001;  // 0x14C  bne $t0, $t1, 0x154
        imem[84] = 32'h20180066;  // 0x150  addi $t8, $zero, 102
        imem[85] = 32'hAC18006C;  // 0x154  sw $t8, 108($zero)
        imem[86] = 32'h20180000;  // 0x158  addi $t8, $zero, 0
        imem[87] = 32'h15080001;  // 0x15C  bne $t0, $t0, 0x164
        imem[88] = 32'h23180001;  // 0x160  addi $t8, $t8, 1
        imem[89] = 32'hAC180070;  // 0x164  sw $t8, 112($zero)
        imem[90] = 32'h2010FFFB;  // 0x168  addi $s0, $zero, -5
        imem[91] = 32'h20180000;  // 0x16C  addi $t8, $zero, 0
        imem[92] = 32'h05010001;  // 0x170  bgez $t0, 0x178
        imem[93] = 32'h20180066;  // 0x174  addi $t8, $zero, 102
        imem[94] = 32'hAC180074;  // 0x178  sw $t8, 116($zero)
        imem[95] = 32'h04010001;  // 0x17C  bgez $zero, 0x184
        imem[96] = 32'h20180066;  // 0x180  addi $t8, $zero, 102
        imem[97] = 32'hAC180078;  // 0x184  sw $t8, 120($zero)
        imem[98] = 32'h06010001;  // 0x188  bgez $s0, 0x190
        imem[99] = 32'h23180001;  // 0x18C  addi $t8, $t8, 1
        imem[100] = 32'hAC18007C;  // 0x190  sw $t8, 124($zero)
        imem[101] = 32'h20180000;  // 0x194  addi $t8, $zero, 0
        imem[102] = 32'h1D000001;  // 0x198  bgtz $t0, 0x1A0
        imem[103] = 32'h20180066;  // 0x19C  addi $t8, $zero, 102
        imem[104] = 32'hAC180080;  // 0x1A0  sw $t8, 128($zero)
        imem[105] = 32'h1C000001;  // 0x1A4  bgtz $zero, 0x1AC
        imem[106] = 32'h23180001;  // 0x1A8  addi $t8, $t8, 1
        imem[107] = 32'hAC180084;  // 0x1AC  sw $t8, 132($zero)
        imem[108] = 32'h1E000001;  // 0x1B0  bgtz $s0, 0x1B8
        imem[109] = 32'h23180001;  // 0x1B4  addi $t8, $t8, 1
        imem[110] = 32'hAC180088;  // 0x1B8  sw $t8, 136($zero)
        imem[111] = 32'h20180000;  // 0x1BC  addi $t8, $zero, 0
        imem[112] = 32'h08000072;  // 0x1C0  j 0x1C8
        imem[113] = 32'h20180066;  // 0x1C4  addi $t8, $zero, 102
        imem[114] = 32'hAC18008C;  // 0x1C8  sw $t8, 140($zero)
        imem[115] = 32'h0C000094;  // 0x1CC  jal 0x250
        imem[116] = 32'hAC1F0090;  // 0x1D0  sw $ra, 144($zero)
        imem[117] = 32'hAC180094;  // 0x1D4  sw $t8, 148($zero)
        imem[118] = 32'h3C190000;  // 0x1D8  lui $t9, 0x0
        imem[119] = 32'h3B3901E8;  // 0x1DC  xori $t9, $t9, 0x1E8
        imem[120] = 32'h03200008;  // 0x1E0  jr $t9
        imem[121] = 32'h20180066;  // 0x1E4  addi $t8, $zero, 102
        imem[122] = 32'h20180000;  // 0x1E8  addi $t8, $zero, 0
        imem[123] = 32'hAC180098;  // 0x1EC  sw $t8, 152($zero)
        imem[124] = 32'h20160000;  // 0x1F0  addi $s6, $zero, 0
        imem[125] = 32'h20150000;  // 0x1F4  addi $s5, $zero, 0
        imem[126] = 32'h41606020;  // 0x1F8  ei
        imem[127] = 32'h00000000;  // 0x1FC  nop
        imem[128] = 32'h41606000;  // 0x200  di
        imem[129] = 32'h00000000;  // 0x204  nop
        imem[130] = 32'h00000000;  // 0x208  nop
        imem[131] = 32'h00000000;  // 0x20C  nop
        imem[132] = 32'hAC16009C;  // 0x210  sw $s6, 156($zero)
        imem[133] = 32'h41606020;  // 0x214  ei
        imem[134] = 32'h02C0B820;  // 0x218  add $s7, $s6, $zero
        imem[135] = 32'h12D7FFFF;  // 0x21C  beq $s6, $s7, 0x21C
        imem[136] = 32'h02C0B820;  // 0x220  add $s7, $s6, $zero
        imem[137] = 32'h12D7FFFF;  // 0x224  beq $s6, $s7, 0x224
        imem[138] = 32'h02C0B820;  // 0x228  add $s7, $s6, $zero
        imem[139] = 32'h12D7FFFF;  // 0x22C  beq $s6, $s7, 0x22C
        imem[140] = 32'h41606000;  // 0x230  di
        imem[141] = 32'h20150000;  // 0x234  addi $s5, $zero, 0
        imem[142] = 32'h41606020;  // 0x238  ei
        imem[143] = 32'h22B50001;  // 0x23C  addi $s5, $s5, 1
        imem[144] = 32'h22B5000A;  // 0x240  addi $s5, $s5, 10
        imem[145] = 32'hAC1500A0;  // 0x244  sw $s5, 160($zero)
        imem[146] = 32'hAC1600A4;  // 0x248  sw $s6, 164($zero)
        imem[147] = 32'h08000093;  // 0x24C  j 0x24C
        imem[148] = 32'h20180007;  // 0x250  addi $t8, $zero, 7
        imem[149] = 32'h03E00008;  // 0x254  jr $ra
        imem[150] = 32'h20020100;  // 0x258  addi $v0, $zero, 256
        imem[151] = 32'hAC0200B0;  // 0x25C  sw $v0, 176($zero)
        imem[152] = 32'h401A7000;  // 0x260  mfc0 $k0, $14
        imem[153] = 32'hAC1A00D0;  // 0x264  sw $k0, 208($zero)
        imem[154] = 32'h22D60001;  // 0x268  addi $s6, $s6, 1
        imem[155] = 32'h41606020;  // 0x26C  ei
        imem[156] = 32'h03400008;  // 0x270  jr $k0
        imem[157] = 32'h20020101;  // 0x274  addi $v0, $zero, 257
        imem[158] = 32'hAC0200B4;  // 0x278  sw $v0, 180($zero)
        imem[159] = 32'h401A7000;  // 0x27C  mfc0 $k0, $14
        imem[160] = 32'hAC1A00D4;  // 0x280  sw $k0, 212($zero)
        imem[161] = 32'hAC1500C0;  // 0x284  sw $s5, 192($zero)
        imem[162] = 32'h22D60001;  // 0x288  addi $s6, $s6, 1
        imem[163] = 32'h41606020;  // 0x28C  ei
        imem[164] = 32'h03400008;  // 0x290  jr $k0
        imem[165] = 32'h20020102;  // 0x294  addi $v0, $zero, 258
        imem[166] = 32'hAC0200B8;  // 0x298  sw $v0, 184($zero)
        imem[167] = 32'h401A7000;  // 0x29C  mfc0 $k0, $14
        imem[168] = 32'hAC1A00D8;  // 0x2A0  sw $k0, 216($zero)
        imem[169] = 32'h22D60001;  // 0x2A4  addi $s6, $s6, 1
        imem[170] = 32'h41606020;  // 0x2A8  ei
        imem[171] = 32'h03400008;  // 0x2AC  jr $k0
        imem[172] = 32'h20020103;  // 0x2B0  addi $v0, $zero, 259
        imem[173] = 32'hAC0200BC;  // 0x2B4  sw $v0, 188($zero)
        imem[174] = 32'h401A7000;  // 0x2B8  mfc0 $k0, $14
        imem[175] = 32'hAC1A00DC;  // 0x2BC  sw $k0, 220($zero)
        imem[176] = 32'h22D60001;  // 0x2C0  addi $s6, $s6, 1
        imem[177] = 32'h41606020;  // 0x2C4  ei
        imem[178] = 32'h03400008;  // 0x2C8  jr $k0

        // reset, two clock edges with rst = 1
        rst    = 1;
        irq    = 0;
        irq_id = 0;

        $display("[SIM ] t=%0t  reset", $time);

        #16;
        rst = 0;

        $display("[SIM ] t=%0t  reset released", $time);
        $display("");

        // the program ends in a "j 0x24C" loop
        wait (pc == 32'h0000024C);
        #40;

        $display("");
        $display("[SIM ] t=%0t  program finished, PC=%h", $time, pc);
        $display("");

        // expected values, one check per result in dmem
        group_start("R-type");
        chk( 0, 32'h0000000D, "add 10+3");
        chk( 1, 32'h00000007, "sub 10-3");
        chk( 2, 32'h00000002, "and 10&3");
        chk( 3, 32'h0000000B, "or 10|3");
        chk( 4, 32'h00000009, "xor 10^3");
        chk( 5, 32'hFFFFFFF4, "nor ~(10|3)");
        chk( 6, 32'h00000001, "slt 3<10");
        chk( 7, 32'h00000000, "slt 10<3");
        chk( 8, 32'h00000001, "slt signed -1<10");
        chk( 9, 32'h00000000, "slt signed 10<-1");
        chk(10, 32'h0000000C, "sll 3<<2");
        chk(11, 32'h00000005, "srl 10>>1");
        chk(12, 32'h0FFFFFFF, "srl logical -1>>4");
        group_end;

        group_start("I-type");
        chk(14, 32'h0000FFF5, "xori zero-extended imm");
        chk(15, 32'h12340000, "lui 0x1234");
        chk(16, 32'hFFFFFFF6, "addi negative imm");
        chk(17, 32'h00000000, "$zero is never written");
        group_end;

        group_start("lb / lw");
        chk(18, 32'h00000001, "lb byte 0 (0x01)");
        chk(19, 32'h0000007F, "lb byte 1 (0x7F)");
        chk(20, 32'hFFFFFFFF, "lb byte 2 (0xFF, sign-ext)");
        chk(21, 32'hFFFFFF80, "lb byte 3 (0x80, sign-ext)");
        chk(22, 32'h80FF7F01, "lw word");
        group_end;

        group_start("Branches");
        chk(24, 32'h00000001, "beq not taken");
        chk(25, 32'h00000000, "beq taken");
        chk(26, 32'h00000006, "bne backward loop, 3 iter");
        chk(29, 32'h00000000, "bgez >0 taken");
        chk(30, 32'h00000000, "bgez ==0 taken");
        chk(31, 32'h00000001, "bgez <0 not taken");
        chk(32, 32'h00000000, "bgtz >0 taken");
        chk(33, 32'h00000001, "bgtz ==0 not taken");
        chk(34, 32'h00000002, "bgtz <0 not taken");
        group_end;

        group_start("Jumps");
        chk(35, 32'h00000000, "j");
        chk(36, 32'h000001D0, "jal return address in $ra");
        chk(37, 32'h00000007, "jal subroutine body ran");
        chk(38, 32'h00000000, "jr");
        group_end;

        group_start("Interrupts");
        chk(39, 32'h00000000, "irq ignored with IE=0");
        chk(40, 32'h0000000B, "ei_shadow, instr re-executed");
        chk(41, 32'h00000004, "4 interrupts taken");
        chk(44, 32'h00000100, "vector 0 handler ran");
        chk(45, 32'h00000101, "vector 1 handler ran");
        chk(46, 32'h00000102, "vector 2 handler ran");
        chk(47, 32'h00000103, "vector 3 handler ran");
        chk(48, 32'h00000001, "addi after ei ran before irq");
        chk(52, 32'h0000021C, "EPC vector 0");
        chk(53, 32'h00000240, "EPC vector 1");
        chk(54, 32'h00000224, "EPC vector 2");
        chk(55, 32'h0000022C, "EPC vector 3");
        group_end;

        $display("======================================");
        $display("%0d tests, %0d passed, %0d failed", passed + errors, passed, errors);
        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TESTS FAILED");
        $display("======================================");
        $display("");

        #20;
        $finish;

    end

    // ---------------------------------------------------------------
    // interrupt stimulus
    // waits for a PC value and raises the request 1 ns after the clock edge
    // ---------------------------------------------------------------

    initial begin

        // 1) request with IE=0 (after di), must be ignored
        wait (pc == 32'h00000204);
        #1; irq_id = 2'd2; irq = 1;
        $display("[STIM] t=%0t  irq_id=2 at PC=%h, IE=0 (must be ignored)", $time, pc);
        @(posedge clk); #1; irq = 0;

        // 2) irq 0 while spinning at 0x21C, IE=1
        wait (pc == 32'h0000021C);
        #1; irq_id = 2'd0; irq = 1;
        $display("[STIM] t=%0t  irq_id=0 at PC=%h", $time, pc);
        @(posedge clk); #1; irq = 0;

        // 3) irq 2 while spinning at 0x224
        wait (pc == 32'h00000224);
        #1; irq_id = 2'd2; irq = 1;
        $display("[STIM] t=%0t  irq_id=2 at PC=%h", $time, pc);
        @(posedge clk); #1; irq = 0;

        // 4) irq 3 while spinning at 0x22C
        wait (pc == 32'h0000022C);
        #1; irq_id = 2'd3; irq = 1;
        $display("[STIM] t=%0t  irq_id=3 at PC=%h", $time, pc);
        @(posedge clk); #1; irq = 0;

        // 5) irq 1 held high from the di/ei sequence (tests ei_shadow),
        //    released when the PC reaches vector 1
        wait (pc == 32'h00000234);
        #1; irq_id = 2'd1; irq = 1;
        $display("[STIM] t=%0t  irq_id=1 held high from PC=%h (di, ei)", $time, pc);

        wait (pc == 32'h00000008);
        #1; irq = 0;
        $display("[STIM] t=%0t  irq_id=1 released", $time);

    end

    // watchdog, in case the program never reaches the end
    initial begin
        #20000;
        errors = errors + 1000;
        $display("");
        $display("[ERROR] timeout, PC=%h never reached 0x24C", pc);
        $finish;
    end

endmodule