
`timescale 1ns / 1ps

module tb_CPU;

    // =========================================
    // INPUTS
    // =========================================

    reg clk;
    reg rst;

    reg [31:0] instr;
    reg [31:0] mem_rd;

    reg irq;
    reg [1:0] irq_id;


    // =========================================
    // OUTPUTS
    // =========================================

    wire [31:0] pc;
    wire [31:0] mem_addr;
    wire [31:0] mem_wd;

    wire mem_en;
    wire mem_rw;


    // =========================================
    // CPU INSTANCE
    // =========================================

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


    // =========================================
    // CLOCK
    // =========================================

    initial clk = 0;

    always #5 clk = ~clk;


    // =========================================
    // MEMORIES
    // =========================================

    reg [31:0] imem [0:63];
    reg [31:0] dmem [0:63];

    integer i;


    // =========================================
    // INSTRUCTION MEMORY
    // Asynchronous read
    // =========================================

    always @(*) begin
        instr = imem[pc[7:2]];
    end


    // =========================================
    // DATA MEMORY
    // Synchronous write
    // =========================================

    always @(posedge clk) begin

        if (!rst && mem_en && !mem_rw) begin

            dmem[mem_addr[7:2]] <= mem_wd;

        end

    end


    // =========================================
    // DATA MEMORY
    // Asynchronous read
    // =========================================

    always @(*) begin

        if (mem_en && mem_rw)
            mem_rd = dmem[mem_addr[7:2]];

        else
            mem_rd = 32'b0;

    end


    // =========================================
    // TEST PROGRAM
    // All 25 real ISA instructions
    // =========================================

    initial begin

        // Initialize memories

        for (i = 0; i < 64; i = i + 1) begin
            imem[i] = 32'h00000000;
            dmem[i] = 32'h00000000;
        end


        // Data for LB test
        // Bytes: 01, 7F, FF, 80

        dmem[1] = 32'h80FF7F01;


        // -------------------------------------
        // 1. ADDI
        // -------------------------------------

        // $t0 = 10
        imem[0] = 32'h2008000A;

        // $t1 = 3
        imem[1] = 32'h20090003;


        // -------------------------------------
        // 2. R-TYPE ARITHMETIC / LOGIC
        // -------------------------------------

        // add $t2, $t0, $t1 = 13
        imem[2] = 32'h01095020;

        // sub $t3, $t0, $t1 = 7
        imem[3] = 32'h01095822;

        // and $t4, $t0, $t1 = 2
        imem[4] = 32'h01096024;

        // or $t5, $t0, $t1 = 11
        imem[5] = 32'h01096825;

        // xor $t6, $t0, $t1 = 9
        imem[6] = 32'h01097026;

        // nor $t7, $t0, $t1
        imem[7] = 32'h01097827;

        // slt $s0, $t1, $t0 = 1
        imem[8] = 32'h0128802A;


        // -------------------------------------
        // 3. SHIFTS
        // -------------------------------------

        // sll $s1, $t1, 2 = 12
        imem[9] = 32'h00098880;

        // srl $s2, $t0, 1 = 5
        imem[10] = 32'h00089042;


        // -------------------------------------
        // 4. IMMEDIATE OPERATIONS
        // -------------------------------------

        // xori $s3, $t0, 0x00FF = 0xF5
        imem[11] = 32'h391300FF;

        // lui $s4, 0x1234 = 0x12340000
        imem[12] = 32'h3C141234;


        // -------------------------------------
        // 5. MEMORY OPERATIONS
        // -------------------------------------

        // sw $t2, 0($zero)
        imem[13] = 32'hAC0A0000;

        // lw $s5, 0($zero)
        imem[14] = 32'h8C150000;

        // lb $s6, 6($zero)
        // Expected: 0xFFFFFFFF
        imem[15] = 32'h80160006;


        // -------------------------------------
        // 6. CONDITIONAL BRANCHES
        // -------------------------------------

        // beq $t0, $t0, target
        // Taken: skip PC 68
        imem[16] = 32'h11080001;

        // Must be skipped
        imem[17] = 32'h2017006F;

        // bne $t0, $t1, target
        // Taken: skip PC 76
        imem[18] = 32'h15090001;

        // Must be skipped
        imem[19] = 32'h201700DE;

        // bgez $t0, target
        // Taken: skip PC 84
        imem[20] = 32'h05010001;

        // Must be skipped
        imem[21] = 32'h2017004D;

        // bgtz $t0, target
        // Taken: skip PC 92
        imem[22] = 32'h1D000001;

        // Must be skipped
        imem[23] = 32'h20170058;


        // -------------------------------------
        // 7. JUMP
        // -------------------------------------

        // j 104
        imem[24] = 32'h0800001A;

        // Must be skipped
        imem[25] = 32'h20170063;


        // -------------------------------------
        // 8. JAL
        // -------------------------------------

        // jal 112
        // $ra = PC + 4 = 108
        imem[26] = 32'h0C00001C;

        // Must be skipped
        imem[27] = 32'h20170029;


        // -------------------------------------
        // 9. JR
        // -------------------------------------

        // $s7 = 128
        imem[28] = 32'h20170080;

        // jr $s7
        imem[29] = 32'h02E00008;


        // -------------------------------------
        // 10. COPROCESSOR 0
        // -------------------------------------

        // mfc0 $t8, $14 (read EPC)
        imem[32] = 32'h40187000;

        // di
        imem[33] = 32'h41606000;

        // ei
        imem[34] = 32'h41606020;


        // -------------------------------------
        // END PROGRAM
        // -------------------------------------

        // j 140 (infinite loop)
        imem[35] = 32'h08000023;


        // =====================================
        // RESET
        // =====================================

        rst = 1;

        irq = 0;
        irq_id = 0;

        #20;
        rst = 0;



        #400;

        $finish;

    end

endmodule
