#por um registo com o endereço dos leds
#por outro registo com o primeiro valor para guardar o valor que vai aparecer nos leds
#ciclo:
  #escrever esse valor nos leds
  #calcular o valor seguinte (incrementar)
  #voltar ao ciclo

.eqv LEDs, 0x1000 #endereco mmio dos leds

.text

main:
    li $s0, 0 # $s0 contador
    li $s1, LEDs # $s1 endereço dos leds
loop:
    sw $s0, 0($s1) #escrever o valor nos leds
    addi $s0, $s0, 1 #incrementar o valor
    j loop #voltar ao ciclo