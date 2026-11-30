.eqv LEDS, 0x1000 #endereco mmio dos leds 
.eqv DELAY, 12500000 # voltas da espera - led

.text

main:   addi $s0, $zero, 0 # $s0 contador
        addi $s1, $zero, LEDS # $s1 endereco dos leds
        
loop:   sw   $s0, 0($s1)            # LEDs <- s0[3:0]
        li   $t0, DELAY             # t0 = DELAY (lui + xori, a ISA nao tem ori)

wait:   addi $t0, $t0, -1           # t0--
        bne  $t0, $zero, wait       # repete ate t0 == 0

        addi $s0, $s0, 1            # contador++
        j    loop                   # volta a mostrar nos LEDs