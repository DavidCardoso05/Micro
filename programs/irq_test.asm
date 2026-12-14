# irq_blink.asm - board test of the BTN1 interrupt (irq_id 1, vector 0x08)
# LD0 and LD1: always on
# LD3        : off until BTN1 is pressed; after that it blinks (1 s period: 0.5 s on, 0.5 s off)
# The handler only sets a flag in DMEM; main does the blinking.

.eqv DELAY, 12500000            # wait loop: 2 instructions per turn, 0.5 s at 50 MHz
.eqv FLAG, 0x7F0                # DMEM word: 1 after the first BTN1 interrupt
.eqv LEDS, 0x1000               # GPIO_LED
.eqv IRQ_IE, 0x1010             # interrupt enable
.eqv IRQ_PEND, 0x1014           # pending requests, write 1 to clear

.text
        j    main               # 0x00 reset
        j    unused_irq         # 0x04 vector 0 (reserved)
        j    handler_btn1       # 0x08 vector 1: BTN1
        j    unused_irq         # 0x0C vector 2 (BTN2, not active yet)
        j    unused_irq         # 0x10 vector 3 (BTN3, not active yet)

unused_irq:
        j    unused_irq         # must never happen: LEDs freeze here

handler_btn1:                   # runs with IE = 0; uses only $k0 and $k1
        addi $k1, $zero, 1
        sw   $k1, FLAG($zero)   # start blinking
        addi $k1, $zero, 2      # bit 1 = BTN1
        sw   $k1, IRQ_PEND($zero) # clear the request (W1C) before returning
        mfc0 $k0, $14           # return sequence: EPC -> $k0
        ei                      # IE = 1, next instruction cannot be interrupted
        jr   $k0                # back to the cancelled instruction

main:
        sw   $zero, FLAG($zero) # not blinking (DMEM is not cleared by reset)
        addi $t0, $zero, 2      # bit 1 = BTN1
        sw   $t0, IRQ_PEND($zero) # clear an old BTN1 request
        sw   $t0, IRQ_IE($zero) # enable BTN1
        ei                      # enable interrupts in the CPU
        addi $s0, $zero, 0      # LD3 state: 0 or 8 (bit 3)

loop:
        lw   $t1, FLAG($zero)
        beq  $t1, $zero, show   # no BTN1 yet: LD3 stays off
        xori $s0, $s0, 8        # toggle LD3
show:
        addi $t2, $s0, 3        # LD1 and LD0 on (+ LD3 state)
        sw   $t2, LEDS($zero)
        li   $t0, DELAY

wait:
        addi $t0, $t0, -1
        bne  $t0, $zero, wait
        j    loop