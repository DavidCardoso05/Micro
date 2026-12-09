# teste_cpu.asm - autoteste do CPU na placa 
#
# So instrucoes reais. Testa as 25 instrucoes.
#
# Cada teste:
#   1. poe o seu numero em $s1 e mostra-o nos LEDs (progresso)
#   2. calcula um resultado com a instrucao a testar
#   3. compara com o valor esperado; se for diferente salta para fail
#
# O que se ve nos LEDs:
#   numero fixo              -> o CPU encravou nesse teste
#   numero a piscar com 0000 -> esse teste falhou
#   1010 <-> 0101 a alternar -> todos os testes passaram
#
# Testes:
#    1 beq, bne, j (e salto para tras)
#    2 bgez, bgtz
#    3 imediatos: addi (sign-ext), lui, xori (zero-ext)
#    4 add, sub
#    5 and, or, xor, nor
#    6 slt (com sinal)
#    7 sll, srl
#    8 $zero nunca muda
#    9 sw, lw
#   10 lb (byte certo e extensao de sinal)
#   11 jal, jr
#   12 mfc0, di, ei
#
# Registos fixos:
#   $s0 = endereco dos LEDs (0x1000)
#   $s1 = numero do teste em curso

        .eqv LEDS, 0x1000           # registo dos LEDs (4 bits)
        .eqv BUF, 0x100             # zona de RAM usada nos testes de memoria
        .eqv DELAY, 0x0060          # lui DELAY -> 0x600000 voltas = ~0,25 s a 50 MHz

        .text
main:   addi $s0, $zero, LEDS

# =============================================================================
# 1: beq, bne, j
# =============================================================================
t01:    addi $s1, $zero, 1
        sw   $s1, 0($s0)
        addi $t0, $zero, 5
        addi $t1, $zero, 5
        addi $t2, $zero, 6
        beq  $t0, $t1, t01a         # 5 == 5: tem de saltar
        j    fail
t01a:   beq  $t0, $t2, fail         # 5 == 6: nao pode saltar
        bne  $t0, $t2, t01b         # 5 != 6: tem de saltar
        j    fail
t01b:   bne  $t0, $t1, fail         # 5 != 5: nao pode saltar
        j    t01c                   # j tem de saltar a instrucao seguinte
        j    fail
t01c:   addi $t3, $zero, 0          # salto para tras (offset negativo)
t01d:   addi $t3, $t3, 1
        bne  $t3, $t2, t01d         # repete ate $t3 = 6
        bne  $t3, $t2, fail

# =============================================================================
# 2: bgez, bgtz
# =============================================================================
t02:    addi $s1, $zero, 2
        sw   $s1, 0($s0)
        addi $t0, $zero, -1         # negativo
        addi $t1, $zero, 0          # zero
        addi $t2, $zero, 1          # positivo
        lui  $t3, 0x8000            # 0x80000000, o mais negativo
        bgez $t2, t02a              # 1 >= 0: salta
        j    fail
t02a:   bgez $t1, t02b              # 0 >= 0: salta
        j    fail
t02b:   bgez $t0, fail              # -1 >= 0: nao salta
        bgez $t3, fail
        bgtz $t2, t02c              # 1 > 0: salta
        j    fail
t02c:   bgtz $t1, fail              # 0 > 0: nao salta
        bgtz $t0, fail
        bgtz $t3, fail

# =============================================================================
# 3: addi, lui, xori
# Cada valor e construido de duas maneiras diferentes e comparado.
# =============================================================================
t03:    addi $s1, $zero, 3
        sw   $s1, 0($s0)
        # addi estende o sinal: -1 = 0xFFFFFFFF
        addi $t0, $zero, -1
        nor  $t1, $zero, $zero      # ~0 = 0xFFFFFFFF
        bne  $t0, $t1, fail
        # addi -32768 = 0xFFFF8000
        addi $t0, $zero, -32768
        lui  $t1, 0xFFFF
        xori $t1, $t1, 0x8000
        bne  $t0, $t1, fail
        # xori estende com zeros: 0x8000 = 0x00008000
        xori $t0, $zero, 0x8000
        addi $t1, $zero, 0x4000
        add  $t1, $t1, $t1          # 0x4000 + 0x4000
        bne  $t0, $t1, fail
        # lui + xori = 0x12345678
        lui  $t0, 0x1234
        xori $t0, $t0, 0x5678
        addi $t1, $zero, 0x1234
        sll  $t1, $t1, 16
        addi $t1, $t1, 0x5678
        bne  $t0, $t1, fail
        # xori inverte bits: 0x12345678 ^ 0xFFFF = 0x1234A987
        xori $t0, $t0, 0xFFFF
        lui  $t1, 0x1234
        addi $t1, $t1, 0x54C4
        addi $t1, $t1, 0x54C3       # 0x12340000 + 0x54C4 + 0x54C3 = 0x1234A987
        bne  $t0, $t1, fail

# =============================================================================
# 4: add, sub
# =============================================================================
t04:    addi $s1, $zero, 4
        sw   $s1, 0($s0)
        # 0x12345678 + 0x11111111 = 0x23456789
        lui  $t0, 0x1234
        xori $t0, $t0, 0x5678
        lui  $t1, 0x1111
        xori $t1, $t1, 0x1111
        add  $t2, $t0, $t1
        lui  $t3, 0x2345
        xori $t3, $t3, 0x6789
        bne  $t2, $t3, fail
        # transporte entre as metades: 0x0000FFFF + 1 = 0x00010000
        xori $t0, $zero, 0xFFFF
        addi $t1, $zero, 1
        add  $t2, $t0, $t1
        lui  $t3, 0x0001
        bne  $t2, $t3, fail
        # numero negativo: 100 + (-30) = 70
        addi $t0, $zero, 100
        addi $t1, $zero, -30
        add  $t2, $t0, $t1
        addi $t3, $zero, 70
        bne  $t2, $t3, fail
        # sub com resultado negativo: 5 - 7 = -2
        addi $t0, $zero, 5
        addi $t1, $zero, 7
        sub  $t2, $t0, $t1
        addi $t3, $zero, -2
        bne  $t2, $t3, fail
        # sub de 32 bits: 0x23456789 - 0x11111111 = 0x12345678
        lui  $t0, 0x2345
        xori $t0, $t0, 0x6789
        lui  $t1, 0x1111
        xori $t1, $t1, 0x1111
        sub  $t2, $t0, $t1
        lui  $t3, 0x1234
        xori $t3, $t3, 0x5678
        bne  $t2, $t3, fail

# =============================================================================
# 5: and, or, xor, nor
# A = 0xFF00F0F0, B = 0x0F0FFF00
# =============================================================================
t05:    addi $s1, $zero, 5
        sw   $s1, 0($s0)
        lui  $t0, 0xFF00
        xori $t0, $t0, 0xF0F0       # A
        lui  $t1, 0x0F0F
        xori $t1, $t1, 0xFF00       # B
        # A and B = 0x0F00F000
        and  $t2, $t0, $t1
        lui  $t3, 0x0F00
        xori $t3, $t3, 0xF000
        bne  $t2, $t3, fail
        # A or B = 0xFF0FFFF0
        or   $t2, $t0, $t1
        lui  $t3, 0xFF0F
        xori $t3, $t3, 0xFFF0
        bne  $t2, $t3, fail
        # A xor B = 0xF00F0FF0
        xor  $t2, $t0, $t1
        lui  $t3, 0xF00F
        xori $t3, $t3, 0x0FF0
        bne  $t2, $t3, fail
        # A nor B = 0x00F0000F
        nor  $t2, $t0, $t1
        lui  $t3, 0x00F0
        xori $t3, $t3, 0x000F
        bne  $t2, $t3, fail

# =============================================================================
# 6: slt (comparacao com sinal)
# =============================================================================
t06:    addi $s1, $zero, 6
        sw   $s1, 0($s0)
        addi $t7, $zero, 1          # resultado "verdadeiro"
        addi $t0, $zero, 3
        addi $t1, $zero, 5
        addi $t2, $zero, -1
        # 3 < 5 = 1
        slt  $t3, $t0, $t1
        bne  $t3, $t7, fail
        # 5 < 3 = 0
        slt  $t3, $t1, $t0
        bne  $t3, $zero, fail
        # 5 < 5 = 0
        slt  $t3, $t1, $t1
        bne  $t3, $zero, fail
        # -1 < 3 = 1 (sem sinal daria 0)
        slt  $t3, $t2, $t0
        bne  $t3, $t7, fail
        # 3 < -1 = 0
        slt  $t3, $t0, $t2
        bne  $t3, $zero, fail
        # 0x80000000 < 0x7FFFFFFF = 1 (a subtracao da overflow)
        lui  $t4, 0x8000
        lui  $t5, 0x7FFF
        xori $t5, $t5, 0xFFFF
        slt  $t3, $t4, $t5
        bne  $t3, $t7, fail
        # 0x7FFFFFFF < 0x80000000 = 0
        slt  $t3, $t5, $t4
        bne  $t3, $zero, fail

# =============================================================================
# 7: sll, srl
# =============================================================================
t07:    addi $s1, $zero, 7
        sw   $s1, 0($s0)
        # 1 << 31 = 0x80000000
        addi $t0, $zero, 1
        sll  $t1, $t0, 31
        lui  $t2, 0x8000
        bne  $t1, $t2, fail
        # 0x80000000 >> 31 = 1 (logico: entra 0 a esquerda)
        srl  $t1, $t2, 31
        bne  $t1, $t0, fail
        # 0xF0000000 >> 4 = 0x0F000000
        lui  $t0, 0xF000
        srl  $t1, $t0, 4
        lui  $t2, 0x0F00
        bne  $t1, $t2, fail
        # 0x12345678 << 4 = 0x23456780
        lui  $t0, 0x1234
        xori $t0, $t0, 0x5678
        sll  $t1, $t0, 4
        lui  $t2, 0x2345
        xori $t2, $t2, 0x6780
        bne  $t1, $t2, fail
        # deslocar 0 nao muda
        srl  $t1, $t0, 0
        bne  $t1, $t0, fail

# =============================================================================
# 8: $zero vale sempre 0
# =============================================================================
t08:    addi $s1, $zero, 8
        sw   $s1, 0($s0)
        addi $t0, $zero, 7
        addi $zero, $zero, 5        # escritas em $zero sao ignoradas
        add  $zero, $t0, $t0
        lui  $zero, 0xFFFF
        sub  $t1, $t0, $t0          # 0 calculado sem usar $zero
        bne  $zero, $t1, fail
        bgtz $zero, fail
        addi $t2, $zero, 0          # $t2 recebe o valor de $zero
        bne  $t2, $t1, fail

# =============================================================================
# 9: sw, lw
# =============================================================================
t09:    addi $s1, $zero, 9
        sw   $s1, 0($s0)
        addi $s2, $zero, BUF        # $s2 = 0x100
        lui  $t0, 0x1234
        xori $t0, $t0, 0x5678       # W1 = 0x12345678
        lui  $t1, 0x89AB
        xori $t1, $t1, 0xCDEF       # W2 = 0x89ABCDEF
        sw   $t0, 0($s2)            # RAM[0x100] = W1
        sw   $t1, 4($s2)            # RAM[0x104] = W2 (nao pode estragar 0x100)
        lw   $t2, 0($s2)
        bne  $t2, $t0, fail
        lw   $t2, 4($s2)
        bne  $t2, $t1, fail
        # offset negativo: 0x108 - 4 = 0x104
        addi $s3, $s2, 8
        lw   $t2, -4($s3)
        bne  $t2, $t1, fail
        # reescrever a mesma posicao
        sw   $t1, 0($s2)
        lw   $t2, 0($s2)
        bne  $t2, $t1, fail
        # ultima palavra da RAM (0x7FC)
        addi $t3, $zero, 0x7FC
        sw   $t0, 0($t3)
        lw   $t2, 0($t3)
        bne  $t2, $t0, fail

# =============================================================================
# 10: lb (little-endian, com extensao de sinal)
# Palavra 0x80FF7F01 em 0x110: bytes 01 7F FF 80
# =============================================================================
t10:    addi $s1, $zero, 10
        sw   $s1, 0($s0)
        lui  $t0, 0x80FF
        xori $t0, $t0, 0x7F01
        sw   $t0, 16($s2)           # RAM[0x110]
        lb   $t1, 16($s2)           # byte 0 = 0x01 -> 1
        addi $t2, $zero, 1
        bne  $t1, $t2, fail
        lb   $t1, 17($s2)           # byte 1 = 0x7F -> 127
        addi $t2, $zero, 127
        bne  $t1, $t2, fail
        lb   $t1, 18($s2)           # byte 2 = 0xFF -> -1
        addi $t2, $zero, -1
        bne  $t1, $t2, fail
        lb   $t1, 19($s2)           # byte 3 = 0x80 -> -128
        addi $t2, $zero, -128
        bne  $t1, $t2, fail
        addi $s3, $s2, 20           # offset negativo: 0x114 - 1 = 0x113
        lb   $t1, -1($s3)
        bne  $t1, $t2, fail

# =============================================================================
# 11: jal, jr
# =============================================================================
t11:    addi $s1, $zero, 11
        sw   $s1, 0($s0)
        addi $t0, $zero, 0
        jal  sub11                  # $ra = ret11, sub11 poe $t0 = 0x55
ret11:  addi $t1, $zero, 0x55
        bne  $t0, $t1, fail         # a subrotina correu?
        addi $t1, $zero, ret11
        bne  $ra, $t1, fail         # $ra = endereco a seguir ao jal?
        addi $t2, $zero, t11a       # jr com outro registo
        jr   $t2
        j    fail
t11a:   j    t12
sub11:  addi $t0, $zero, 0x55
        jr   $ra
        j    fail

# =============================================================================
# 12: mfc0, di, ei
# Sem interrupcoes o EPC fica a 0 desde o reset.
# =============================================================================
t12:    addi $s1, $zero, 12
        sw   $s1, 0($s0)
        addi $t0, $zero, -1
        mfc0 $t0, $14               # $t0 = EPC = 0
        bne  $t0, $zero, fail
        addi $t1, $zero, 0x77
        ei                          # ei/di nao escrevem registos nem saltam
        di
        ei
        di
        addi $t2, $zero, 0x77
        bne  $t1, $t2, fail
        bne  $zero, $t0, fail

# =============================================================================
# passou: LEDs alternam 1010 <-> 0101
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
# falhou: numero do teste ($s1) a piscar com 0000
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
