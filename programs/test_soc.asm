# test_soc.asm - SoC self-test on the board (zybo_top)
#
# Real instructions only (no pseudo-instructions). test_cpu.asm checks the
# instructions; this program checks what the SoC adds around the CPU:
# the instruction memory, the data memory, the address decoding and the
# LED register.
#
# Each test:
#   1. puts its number in $s1 and shows it on the LEDs (progress)
#   2. accesses a memory or register of the SoC
#   3. compares with the expected value; jumps to fail if different
#
# What the LEDs show:
#   fixed number               -> the CPU hung in that test
#   number blinking with 0000  -> that test failed
#   1010 <-> 0101 alternating  -> all tests passed
#
# Tests:
#   1 IMEM: code at the last addresses of the instruction memory runs
#   2 DMEM: every address bit selects a different word (no aliasing)
#   3 address decoding: outside the RAM nothing is written, reads give 0
#   4 LED register: read-back, only 4 bits, separate from the RAM
#
# SoC memory map (soc.v):
#   0x0000 - 0x07FF  data RAM (512 words)
#   0x1000           LED register (4 bits, read/write)
#   anything else    unmapped: writes ignored, reads 0
#
# Fixed registers:
#   $s0 = LED address (0x1000)
#   $s1 = number of the current test
#   $s7 = 0xFFFFFFFF, marker value stored in RAM[0]

        .eqv LEDS, 0x1000           # LED register (4 bits)
        .eqv RAM_END, 0x800         # first address after the RAM
        .eqv DELAY, 0x0060          # lui DELAY -> 0x600000 loops = ~0.25 s at 50 MHz

        .text
main:   addi $s0, $zero, LEDS
        addi $s7, $zero, -1         # marker 0xFFFFFFFF

# =============================================================================
# 1: IMEM - jump to a subroutine at the end of the instruction memory (0x7F4)
# If the IMEM ignored the high address bits, the PC would read other code.
# =============================================================================
t1:     addi $s1, $zero, 1
        sw   $s1, 0($s0)
        addi $t0, $zero, 0
        jal  far                    # far is at 0x7F4, sets $t0 = 0x77
        addi $t1, $zero, 0x77
        bne  $t0, $t1, fail

# =============================================================================
# 2: DMEM - walking one on the address bits
# Writes each address 0x004, 0x008, 0x010, ..., 0x400 with its own address
# as the value, and 0xFFFFFFFF at 0x000. Only after writing all of them, reads
# them back. If two addresses used the same word, the last write would have
# overwritten the first one.
# =============================================================================
t2:     addi $s1, $zero, 2
        sw   $s1, 0($s0)
        addi $t1, $zero, RAM_END    # loop end
        sw   $s7, 0($zero)          # RAM[0x000] = 0xFFFFFFFF
        addi $t0, $zero, 4          # first address: bit 2
t2w:    sw   $t0, 0($t0)            # RAM[addr] = addr
        sll  $t0, $t0, 1            # next address bit
        bne  $t0, $t1, t2w
        lw   $t2, 0($zero)          # RAM[0x000] still 0xFFFFFFFF?
        bne  $t2, $s7, fail
        addi $t0, $zero, 4
t2r:    lw   $t2, 0($t0)            # RAM[addr] still addr?
        bne  $t2, $t0, fail
        sll  $t0, $t0, 1
        bne  $t0, $t1, t2r
        # last word of the RAM
        addi $t0, $zero, 0x7FC
        sw   $t0, 0($t0)
        lw   $t2, 0($t0)
        bne  $t2, $t0, fail

# =============================================================================
# 3: address decoding - outside the RAM
# 0x800, 0x1004 and 0x2000 have the same low bits as RAM[0x000]. Without the
# decoding, writing there would overwrite RAM[0x000].
# =============================================================================
t3:     addi $s1, $zero, 3
        sw   $s1, 0($s0)
        sw   $s7, 0($zero)          # RAM[0x000] = 0xFFFFFFFF
        addi $t0, $zero, 0x55
        # 0x800: first address after the RAM
        addi $t1, $zero, RAM_END
        sw   $t0, 0($t1)            # must be ignored
        lw   $t2, 0($t1)            # unmapped: reads 0
        bne  $t2, $zero, fail
        # 0x1004: next to the LED register, not used
        sw   $t0, 4($s0)            # must be ignored
        lw   $t2, 4($s0)
        bne  $t2, $zero, fail
        # 0x2000
        addi $t1, $zero, 0x2000
        sw   $t0, 0($t1)            # must be ignored
        lw   $t2, 0($t1)
        bne  $t2, $zero, fail
        # none of the writes reached the RAM
        lw   $t2, 0($zero)
        bne  $t2, $s7, fail

# =============================================================================
# 4: LED register
# =============================================================================
t4:     addi $s1, $zero, 4
        sw   $s1, 0($s0)
        sw   $s7, 0($zero)          # RAM[0x000] = 0xFFFFFFFF
        # read-back: write 0xFFFFFFF5, read 0x00000005 (only 4 bits exist)
        addi $t0, $zero, -11        # 0xFFFFFFF5
        sw   $t0, 0($s0)
        lw   $t2, 0($s0)
        addi $t3, $zero, 5
        bne  $t2, $t3, fail
        # writing the LEDs did not change RAM[0x000] (same low address bits)
        lw   $t2, 0($zero)
        bne  $t2, $s7, fail
        # writing the RAM does not change the LEDs
        sw   $zero, 0($zero)
        lw   $t2, 0($s0)
        bne  $t2, $t3, fail
        # writing 0x1004 does not change the LEDs
        sw   $zero, 4($s0)
        lw   $t2, 0($s0)
        bne  $t2, $t3, fail
        j    pass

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

# =============================================================================
# subroutine for test 1, in the last 3 words of the IMEM (0x7F4 - 0x7FC)
# =============================================================================
        .org 0x7F4
far:    addi $t0, $zero, 0x77
        jr   $ra
        j    fail
