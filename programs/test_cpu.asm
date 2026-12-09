# test_cpu.asm - CPU self-test on the board (zybo_top)
#
# One test per instruction
# type: if a type is broken, its test fails.
#
# Each test:
#   1. puts its number in $s1 and shows it on the LEDs (progress)
#   2. computes a result with the instruction under test
#   3. compares it with the expected value; jumps to fail if different
#
# What the LEDs show:
#   fixed number               -> the CPU hung in that test
#   number blinking with 0000  -> that test failed
#   1010 <-> 0101 alternating  -> all tests passed
#
# Tests:
#   1 branches and jump: beq, bne, j
#   2 R-type ALU: add, sub, and, or, slt
#   3 immediates: addi (sign-extended), lui, xori (zero-extended)
#   4 shifts: sll, srl
#   5 memory: sw, lw, lb
#   6 subroutine: jal, jr
#
# Fixed registers:
#   $s0 = LED address (0x1000)
#   $s1 = number of the current test

        .eqv LEDS, 0x1000           # LED register (4 bits)
        .eqv BUF, 0x100             # RAM area used by the memory test
        .eqv DELAY, 0x0060          # lui DELAY -> 0x600000 loops = ~0.25 s at 50 MHz

        .text
main:   addi $s0, $zero, LEDS

# =============================================================================
# 1: beq, bne, j
# Each branch is tested both when it must jump and when it must not.
# =============================================================================
t1:     addi $s1, $zero, 1
        sw   $s1, 0($s0)
        addi $t0, $zero, 5
        addi $t1, $zero, 5
        addi $t2, $zero, 6
        beq  $t0, $t1, t1a          # 5 == 5: must jump
        j    fail
t1a:    beq  $t0, $t2, fail         # 5 == 6: must not jump
        bne  $t0, $t2, t1b          # 5 != 6: must jump
        j    fail
t1b:    bne  $t0, $t1, fail         # 5 != 5: must not jump
        j    t2                     # j must skip the next instruction
        j    fail

# =============================================================================
# 2: add, sub, and, or, slt
# A = 12 (1100), B = 10 (1010)
# =============================================================================
t2:     addi $s1, $zero, 2
        sw   $s1, 0($s0)
        addi $t0, $zero, 12         # A
        addi $t1, $zero, 10         # B
        add  $t2, $t0, $t1          # 12 + 10 = 22
        addi $t3, $zero, 22
        bne  $t2, $t3, fail
        sub  $t2, $t0, $t1          # 12 - 10 = 2
        addi $t3, $zero, 2
        bne  $t2, $t3, fail
        and  $t2, $t0, $t1          # 1100 and 1010 = 1000
        addi $t3, $zero, 8
        bne  $t2, $t3, fail
        or   $t2, $t0, $t1          # 1100 or 1010 = 1110
        addi $t3, $zero, 14
        bne  $t2, $t3, fail
        slt  $t2, $t1, $t0          # 10 < 12 = 1
        addi $t3, $zero, 1
        bne  $t2, $t3, fail

# =============================================================================
# 3: addi, lui, xori
# =============================================================================
t3:     addi $s1, $zero, 3
        sw   $s1, 0($s0)
        # addi sign-extends: -5 + 5 = 0 (without sign extension it gives 0x10000)
        addi $t0, $zero, -5
        addi $t0, $t0, 5
        bne  $t0, $zero, fail
        # lui 1 = 0x00010000, the same as 0x0000FFFF + 1
        # (xori zero-extends: if it sign-extended, 0xFFFF + 1 would give 0)
        lui  $t0, 1
        xori $t1, $zero, 0xFFFF
        addi $t1, $t1, 1
        bne  $t0, $t1, fail

# =============================================================================
# 4: sll, srl
# =============================================================================
t4:     addi $s1, $zero, 4
        sw   $s1, 0($s0)
        # 1 << 4 = 16
        addi $t0, $zero, 1
        sll  $t1, $t0, 4
        addi $t2, $zero, 16
        bne  $t1, $t2, fail
        # 0x80000000 >> 31 = 1 (logical shift: zeros come in from the left)
        lui  $t1, 0x8000
        srl  $t1, $t1, 31
        bne  $t1, $t0, fail

# =============================================================================
# 5: sw, lw, lb
# =============================================================================
t5:     addi $s1, $zero, 5
        sw   $s1, 0($s0)
        addi $s2, $zero, BUF        # $s2 = 0x100
        addi $t0, $zero, 0x1234
        addi $t1, $zero, 0x5678
        sw   $t0, 0($s2)            # RAM[0x100] = 0x1234
        sw   $t1, 4($s2)            # RAM[0x104] = 0x5678 (must not overwrite 0x100)
        lw   $t2, 0($s2)
        bne  $t2, $t0, fail
        lw   $t2, 4($s2)
        bne  $t2, $t1, fail
        # lb: -2 = 0xFFFFFFFE, byte 0 (little-endian) = 0xFE -> sign-extended = -2
        addi $t0, $zero, -2
        sw   $t0, 8($s2)            # RAM[0x108] = 0xFFFFFFFE
        lb   $t2, 8($s2)
        bne  $t2, $t0, fail

# =============================================================================
# 6: jal, jr
# =============================================================================
t6:     addi $s1, $zero, 6
        sw   $s1, 0($s0)
        addi $t0, $zero, 0
        jal  sub6                   # $ra = ret6, sub6 sets $t0 = 0x55
ret6:   addi $t1, $zero, 0x55
        bne  $t0, $t1, fail         # did the subroutine run?
        addi $t1, $zero, ret6
        bne  $ra, $t1, fail         # $ra = address after the jal?
        j    pass
sub6:   addi $t0, $zero, 0x55
        jr   $ra
        j    fail

# =============================================================================
# pass: LEDs alternate 1010 <-> 0101
# =============================================================================
pass:   addi $t0, $zero, 0xA
        sw   $t0, 0($s0)
        lui  $t9, DELAY
pass1:  addi $t9, $t9, -1
        bne  $t9, $zero, pass1
        addi $t0, $zero, 0x5
        sw   $t0, 0($s0)
        lui  $t9, DELAY
pass2:  addi $t9, $t9, -1
        bne  $t9, $zero, pass2
        j    pass

# =============================================================================
# fail: test number ($s1) blinking with 0000
# =============================================================================
fail:   sw   $s1, 0($s0)
        lui  $t9, DELAY
fail1:  addi $t9, $t9, -1
        bne  $t9, $zero, fail1
        sw   $zero, 0($s0)
        lui  $t9, DELAY
fail2:  addi $t9, $t9, -1
        bne  $t9, $zero, fail2
        j    fail
