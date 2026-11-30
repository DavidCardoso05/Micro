# timing.asm - program for timing analysis (WNS) only, with soc as top.
# The IMEM is a constant ROM, so synthesis removes the logic of any instruction
# that is not in the program and of any result that is never used. This program
# uses all 25 instructions and folds every result into an accumulator ($s0),
# which feeds branch conditions, the next seed and the LED register.
# Runs forever. The LED pattern has no meaning.

        .eqv LEDS, 0x1000           # 4-bit LED register (sw writes, lw reads back)
        .eqv BUF,  0x100            # DMEM scratch buffer

        .text
        j    main                   # 0x000: reset

# ---------- constants (run once) ----------
main:   li   $s1, LEDS              # LED register address
        li   $s2, BUF               # DMEM buffer address
        li   $s4, 0x12F07E81        # test word, bytes 81 7E F0 12 (two >= 0x80)
        lui  $s5, 0x6D2B            # second constant, built by hand
        xori $s5, $s5, 0x94C7       # s5 = 0x6D2B94C7
        move $s3, $s4               # seed, changes every pass
        move $s0, $zero             # accumulator

# ---------- body (forever) ----------
body:   di                          # CP0: IE = 0

        # R-type ALU on computed values
        add  $t0, $s3, $s5
        sub  $t1, $s3, $s5
        and  $t2, $t0, $t1
        or   $t3, $t0, $t1
        xor  $t4, $t2, $t3
        nor  $t5, $t4, $s0
        slt  $t6, $t1, $t0          # signed compare
        sll  $t7, $t5, 7
        srl  $t8, $t5, 11
        xor  $s0, $s0, $t4
        xor  $s0, $s0, $t5
        add  $s0, $s0, $t6
        xor  $s0, $s0, $t7
        add  $s0, $s0, $t8

        # I-type ALU
        addi $t0, $s0, -12345       # negative immediate: sign extension
        xori $t1, $s0, 0xA5C3       # zero extension
        lui  $t2, 0x8001
        xor  $t2, $t2, $t0
        xor  $s0, $s0, $t1
        add  $s0, $s0, $t2

        # bgez / bgtz on computed values: each skips one accumulator update
        sub  $t3, $s0, $s3
        bgez $t3, ge0
        sub  $s0, $s0, $t3          # only if t3 < 0
ge0:    add  $t4, $s0, $t3
        bgtz $t4, gt0
        nor  $s0, $s0, $t4          # only if t4 <= 0
gt0:

        # DMEM: store, read the word back, read the 4 bytes with sign extension
        sw   $s4, 0($s2)            # BUF+0 = 0x12F07E81
        sw   $s0, 4($s2)            # BUF+4 = accumulator
        lw   $t0, 0($s2)
        xor  $s0, $s0, $t0
        lb   $t1, 0($s2)            # 0x81 -> FFFFFF81
        xor  $s0, $s0, $t1
        lb   $t2, 1($s2)            # 0x7E -> 0000007E
        add  $s0, $s0, $t2
        lb   $t3, 2($s2)            # 0xF0 -> FFFFFFF0
        xor  $s0, $s0, $t3
        lb   $t4, 3($s2)            # 0x12 -> 00000012
        add  $s0, $s0, $t4
        lw   $t5, 4($s2)            # stored accumulator back
        xor  $s0, $s0, $t5

        # beq: the loaded word must match the stored one
        beq  $t0, $s4, rd_ok
        addi $s0, $s0, 1            # mismatch only
rd_ok:

        # bne: short loop, 1..8 passes taken from the seed
        srl  $t6, $s3, 29
        addi $t6, $t6, 1
spin:   sll  $t7, $s0, 3
        xor  $s0, $s0, $t7
        addi $t6, $t6, -1
        bne  $t6, $zero, spin

        # CP0: read EPC, enable interrupts
        mfc0 $t8, $14
        xor  $s0, $s0, $t8
        ei

        # LEDs: read back, fold the accumulator to 4 bits, write
        lw   $t9, 0($s1)
        xor  $s0, $s0, $t9
        move $a0, $s0
        jal  fold
        sw   $v0, 0($s1)            # LEDs <- folded accumulator

        # next seed depends on the full result
        xor  $s3, $s3, $s0
        add  $s3, $s3, $v0
        j    body

# ---------- fold: v0[3:0] = xor of the 8 nibbles of a0 ----------
fold:   srl  $t0, $a0, 16
        xor  $v0, $a0, $t0
        srl  $t0, $v0, 8
        xor  $v0, $v0, $t0
        srl  $t0, $v0, 4
        xor  $v0, $v0, $t0
        jr   $ra
