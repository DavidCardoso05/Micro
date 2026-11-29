        .eqv LEDS,  0x1000
        .eqv DELAY, 12500000

        .text
main:   addi $s0, $zero, 0          # contador mostrado nos LEDs
        addi $s1, $zero, LEDS       # s1 = endereco dos LEDs

loop:   sw   $s0, 0($s1)            # LEDs <- s0[3:0]
        li   $t0, DELAY             # (lui + xori: a ISA nao tem ori)
wait:   addi $t0, $t0, -1
        bne  $t0, $zero, wait       # 2 ciclos por volta
        addi $s0, $s0, 1
        j    loop