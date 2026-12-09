# test_zybo_top.asm - board test of zybo_top (clock, reset and LED pins)
#
# Real instructions only (no pseudo-instructions). test_cpu.asm and
# test_soc.asm check the CPU and the SoC; this program checks what zybo_top
# adds: the MMCM (125 MHz -> 50 MHz), the reset synchroniser (BTN0) and the
# LED pins in the XDC.
#
# The program is a binary counter on the LEDs that counts once every
# 0.5 s exactly (25 000 000 cycles at 50 MHz). The counter itself is in $s1.
#
# What to check on the board:
#   clock: LD0 changes every 0.5 s; a full count 0..15 takes 8 s
#          (with a wrong clock, e.g. 125 MHz, it would take 3.2 s)
#   pins:  the LEDs count in binary, LD0 is the least significant bit
#          0000, 0001, 0010, 0011, ..., 1111, 0000, ...
#   reset: while BTN0 is held the LEDs are 0000; on release the count
#          restarts from 0000
#
# Cycles per count (single-cycle CPU: 1 instruction = 1 cycle):
#   sw, addi, sll, lui, xori, j    6 cycles
#   delay loop (addi + bne)        2 * N cycles
#   total = 2 * N + 6 = 25 000 000  ->  N = 12 499 997 = 0x00BEBC1D
#
# Fixed registers:
#   $s0 = LED address (0x1000)
#   $s1 = counter

        .eqv LEDS, 0x1000           # LED register (4 bits)
        .eqv N_HI, 0x00BE           # N = 0x00BEBC1D = 12 499 997 loops
        .eqv N_LO, 0xBC1D

        .text
main:   addi $s0, $zero, LEDS
        addi $s1, $zero, 0          # counter starts at 0

loop:   sw   $s1, 0($s0)            # show the counter (only 4 bits reach the LEDs)
        addi $s1, $s1, 1            # next value
        sll  $zero, $zero, 0        # does nothing: 1 cycle so the total is exact
        lui  $t9, N_HI              # $t9 = 0x00BE0000
        xori $t9, $t9, N_LO         # $t9 = 0x00BEBC1D
delay:  addi $t9, $t9, -1
        bne  $t9, $zero, delay      # repeats N times, 2 cycles each
        j    loop
