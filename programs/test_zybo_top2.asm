# test_zybo_top2.asm - one LED blinking at a time, with different delays (zybo_top)
#
# Real instructions only (no pseudo-instructions). The main loop calls the
# function blink with jal, once per LED; each call blinks one LED with its own
# delay and number of blinks. All delays come from one function, delay, that
# waits $a0 milliseconds exactly (50 000 cycles per ms at 50 MHz).
#
# Sequence (repeats forever, ~6.2 s):
#   1. LD0 blinks 4 times, 250 ms on / 250 ms off    2.0 s
#   2. LD1 blinks 2 times, 500 ms on / 500 ms off    2.0 s
#   3. LD2 blinks 5 times, 100 ms on / 100 ms off    1.0 s
#   4. LD3 blinks 3 times, 200 ms on / 200 ms off    1.2 s
#
# Functions and their arguments:
#   blink(a1 = LED pattern, a2 = ms, a3 = times)
#   delay(a0 = ms)                a0 must be >= 1
#
# Return address: blink calls delay with jal, which overwrites $ra. So blink
# first copies $ra to $s7 and returns with jr $s7.
# (Only one level of calls besides delay, so no stack is needed.)
#
# Fixed registers:
#   $s0 = LED address (0x1000)
#   $s7 = return address of blink

        .eqv LEDS, 0x1000           # LED register (4 bits)
        .eqv MS_LOOPS, 24998        # inner loop of delay: 2 * 24998 + 4 = 50 000 cycles = 1 ms

        .text
main:   addi $s0, $zero, LEDS

loop:   # 1. LD0 blinks 4 times, 250 ms
        addi $a1, $zero, 0x1        # 0001
        addi $a2, $zero, 250
        addi $a3, $zero, 4
        jal  blink
        # 2. LD1 blinks 2 times, 500 ms
        addi $a1, $zero, 0x2        # 0010
        addi $a2, $zero, 500
        addi $a3, $zero, 2
        jal  blink
        # 3. LD2 blinks 5 times, 100 ms
        addi $a1, $zero, 0x4        # 0100
        addi $a2, $zero, 100
        addi $a3, $zero, 5
        jal  blink
        # 4. LD3 blinks 3 times, 200 ms
        addi $a1, $zero, 0x8        # 1000
        addi $a2, $zero, 200
        addi $a3, $zero, 3
        jal  blink
        j    loop

# =============================================================================
# blink: LEDs = $a1 for $a2 ms, then 0000 for $a2 ms, $a3 times
# =============================================================================
blink:  add  $s7, $ra, $zero        # save the return address
blink1: sw   $a1, 0($s0)            # LED on
        add  $a0, $a2, $zero
        jal  delay
        sw   $zero, 0($s0)          # LED off
        add  $a0, $a2, $zero
        jal  delay
        addi $a3, $a3, -1
        bne  $a3, $zero, blink1
        jr   $s7

# =============================================================================
# delay: waits $a0 milliseconds (uses $a0 and $t9)
# Cycles per ms: addi + 2 * MS_LOOPS + sll + addi + bne = 2 * 24998 + 4 = 50 000
# =============================================================================
delay:  addi $t9, $zero, MS_LOOPS
dly1:   addi $t9, $t9, -1
        bne  $t9, $zero, dly1       # 1 ms
        sll  $zero, $zero, 0        # does nothing: 1 cycle so 1 ms is exact
        addi $a0, $a0, -1
        bne  $a0, $zero, delay      # next ms
        jr   $ra
