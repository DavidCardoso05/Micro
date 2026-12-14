# MIPS32 em Verilog — Zybo Z7-10

*Arquitetura de Microprocessadores Avançada*, Universidade do Minho.
David Cardoso · Ana Sofia Cunha

Processador MIPS de 32 bits **single-cycle** (arquitetura Harvard) em Verilog-2001,
desenvolvido bloco a bloco para a placa Zybo Z7-10 (Zynq-7010, `xc7z010clg400-1`,
só a lógica programável). Executa 25 instruções (17 comuns à turma + 8 do grupo),
**todas num único ciclo de relógio**, incluindo `lw` e `lb`. Suporta interrupções
através de um coprocessador 0 simplificado (EPC, enable de interrupções, `ei`/`di`)
com quatro vetores (`0x04 + 4·irq_id`).

## Estado (2026-12-13)

| Passo | Estado |
|---|---|
| 1 — CPU, memórias, SoC, `zybo_top` | Feito; testado em simulação e na placa (`test_cpu`, `test_soc`, `test_zybo_top`) |
| 2A — GPIO (LEDs, switches, botões) com MMIO | Feito em simulação (`tb_debounce`, `tb_data_mem_subsystem`, `tb_soc`); falta testar na placa |
| 2B — Interrupções do GPIO | Registos `GPIO_IE`/`GPIO_IS` e sinal `o_irq` já existem no `gpio.v`; falta ligar o `o_irq` ao CPU, o `tb_gpio` e um programa com handler |

Pendentes conhecidos:

- `sim/tb_zybo_top.mem` contém o programa `test_soc` em vez do contador que o
  `tb_zybo_top` espera (recuperar com `git checkout fa01cd5 -- sim/tb_zybo_top.mem`).
- `programs/test_soc.asm`, teste 3: ainda usa `0x1004` como endereço "não usado",
  mas agora é o `GPIO_SW`; mudar para `0x1014` (reservado).
- No Vivado, usar `constraints/zybo_z7_10.xdc` (tem switches e botões); o antigo
  XDC com `i_btn_rst` já não corresponde aos portos do `zybo_top`.

## Estrutura do repositório

| Pasta | Conteúdo |
|---|---|
| `rtl/` | Módulos sintetizáveis |
| `sim/` | Testbenches (`tb_<módulo>.v`) e os `.mem` que usam |
| `ip/` | Configuração dos IPs Vivado (só o `.xci`; o resto é gerado) |
| `programs/` | Programas em assembly (`.asm`) e o `program.mem` carregado na IMEM |
| `tools/` | Assembler em Python |
| `constraints/` | Ficheiros `.xdc` |
| `scripts/` | Scripts que recriam o projeto Vivado; `check_xpr.sh` |
| `.githooks/` | Hook de pre-commit (ver abaixo) |

### Hierarquia (`rtl/`)

```
zybo_top            topo da placa: MMCM 125 → 50 MHz, BUFG, sincronizador de reset
└── soc             sistema (topo de simulação do tb_soc)
    ├── cpu
    │   ├── control_unit
    │   └── datapath  (register_file, sign_ext, alu, load_ext, next_pc, cop0)
    ├── instruction_memory
    └── data_mem_subsystem      descodificação de endereços e MUX de leitura
        ├── data_memory         RAM de dados (0x0000–0x07FF)
        └── gpio                registos MMIO (0x1000–0x10FF)
            ├── debounce (switches)
            └── debounce (botões BTN1–BTN3)
```

| Ficheiro | Função |
|---|---|
| `zybo_top.v` | Topo da placa: gera o relógio de 50 MHz (`MMCME2_BASE` + `BUFG`), sincroniza o reset (BTN0) e manda ao SoC os switches e os botões BTN1–BTN3 (bit 0 a 0) |
| `soc.v` | Só ligações: CPU, memória de instruções e subsistema de memória de dados |
| `cpu.v` | Só instancia e liga a unidade de controlo e o datapath |
| `control_unit.v` | Unidade de controlo combinacional: descodificação, condição de branch, escolha do próximo PC, cancelamento por interrupção |
| `datapath.v` | PC, banco de registos, ALU, extensões, CP0 e muxes (RegDst, ALUSrc, write-back) |
| `alu.v` | ALU de 32 bits (AND, OR, ADD, XOR, SLL, SRL, SUB, SLT, NOR, LUI) |
| `register_file.v` | Banco de 32 registos: duas cópias do IP `rf_dpram`; escritas em `$0` bloqueadas |
| `next_pc.v` | Próximo PC: PC+4, branch, jump, `jr` e vetores de interrupção |
| `cop0.v` | Coprocessador 0: EPC, enable de interrupções, `ei_shadow` e aceitação do pedido |
| `sign_ext.v` | Extensão do imediato de 16 bits (com sinal ou com zeros) |
| `load_ext.v` | Seleção de byte e extensão de sinal para `lb` / `lw` |
| `instruction_memory.v` | ROM de 512 palavras em LUTs, leitura assíncrona, inicializada a partir de um `.mem` |
| `data_memory.v` | RAM de dados de 512 palavras em LUT RAM (IP `dist_mem_gen_0`): escrita síncrona, leitura assíncrona |
| `data_mem_subsystem.v` | Descodificação de endereços (`dmem_sel`, `mmio_sel`), enable da RAM e do GPIO, MUX de leitura (RAM, GPIO ou 0) |
| `gpio.v` | Registos MMIO: LEDs, switches, botões, `GPIO_IE`, `GPIO_IS`; deteção de flanco e pedido de interrupção `o_irq` |
| `debounce.v` | Sincronizador de 2 FF + filtro de ressaltos por contador (largura `WIDTH` configurável) |

O tempo de debounce é o parâmetro `DB_CNT` (por omissão 500 000 ciclos = 10 ms a
50 MHz). Passa por `zybo_top` → `soc` → `data_mem_subsystem` → `gpio`
(`DEBOUNCE_CNT`) → `debounce` (`CNT_MAX`); os testbenches usam um valor pequeno (8).

### Mapa de memória (Harvard)

| Espaço | Endereços | Conteúdo |
|---|---|---|
| Instruções | `0x0000` | reset: `j main` |
| Instruções | `0x0004`–`0x0010` | vetores de interrupção 0–3 (`j handler_n`) |
| Instruções | `0x0014`–`0x07FF` | handlers e `main` |
| Dados | `0x0000`–`0x07FF` | RAM de dados (começa a zero; não tem conteúdo inicial) |
| Dados | `0x1000`–`0x1010` | registos do GPIO (ver abaixo) |
| Dados | `0x1014`–`0x10FF` | reservado: leitura devolve 0, escrita ignorada |
| Dados | resto | não mapeado: leitura devolve 0, escrita ignorada |

### Registos do GPIO

Só os bits 3..0 existem (bit *n* = LED/SW/BTN *n*); os bits 31..4 leem 0.

| Endereço | Nome | Acesso | Função |
|---|---|---|---|
| `0x1000` | `GPIO_LED` | R/W | LEDs LD0–LD3 |
| `0x1004` | `GPIO_SW` | R | Switches SW0–SW3 (sincronizados e sem ressaltos) |
| `0x1008` | `GPIO_BTN` | R | Botões BTN1–BTN3 (sincronizados e sem ressaltos); bit 0 lê sempre 0 |
| `0x100C` | `GPIO_IE` | R/W | Enable de interrupção por botão; bit 0 não implementado (lê 0) |
| `0x1010` | `GPIO_IS` | R/W1C | Estado de interrupção: o bit fica a 1 no flanco de subida do botão (mesmo com `IE = 0`) e só volta a 0 quando o software escreve 1 nesse bit |

- Pedido de interrupção: `o_irq = |(GPIO_IS & GPIO_IE)`. Um só vetor
  (`irq_id = 0`), sem prioridade em hardware: o handler lê `GPIO_IS` e decide a
  ordem.
- Se no mesmo ciclo chegar um flanco novo e uma escrita W1C ao mesmo bit, ganha o
  flanco (não se perdem carregares de botão).
- BTN0 é o reset, por isso não é fonte de interrupção. BTN4 e BTN5 da placa estão
  ligados ao processador ARM (MIO50/51) e não estão disponíveis na lógica
  programável.
- Antes de ligar um bit em `GPIO_IE`, o software deve limpar esse bit em
  `GPIO_IS`, senão um carregar antigo dispara logo a interrupção.

Epílogo de um handler: `mfc0 $k0, $14` → `ei` → `jr $k0`.

### Testbenches (`sim/`)

Um por módulo: `tb_alu.v`, `tb_register_file.v`, `tb_sign_ext.v`, `tb_load_ext.v`,
`tb_next_pc.v`, `tb_cop0.v`, `tb_datapath.v`, `tb_control_unit.v`,
`tb_instruction_memory.v` (+ `tb_instruction_memory.mem`), `tb_data_memory.v`,
`tb_debounce.v`, `tb_data_mem_subsystem.v`. Integração:

- `tb_cpu.v` — CPU com memórias comportamentais no próprio testbench; programa de
  teste com todas as instruções e interrupções nos quatro vetores; resultados
  verificados na memória de dados.
- `tb_data_mem_subsystem.v` — RAM, LEDs, switches e botões (com ressaltos e
  glitches), endereços não mapeados e reset.
- `tb_soc.v` — SoC completo; o programa é escrito na IMEM pelo próprio testbench.
  Verifica LEDs, RAM, leitura dos LEDs, e switches e botões com ressaltos.
- `tb_zybo_top.v` (+ `tb_zybo_top.mem`) — placa completa com MMCM; verifica as
  escritas do programa contador nos LEDs.

Ainda não há testes para `GPIO_IE`, `GPIO_IS` (W1C) e `o_irq` (previsto um
`tb_gpio.v`).

### Assembler (`tools/`)

| Ficheiro | Função |
|---|---|
| `isa.py` | Definição da ISA: registos, campos, tabela de instruções, `encode()` e `decode()` |
| `assembler.py` | Assembler de duas passagens: `.asm` → `.mem` (formato `$readmemh`); suporta `.org`, `.eqv` e expressões com etiquetas |

Gerar o programa da IMEM (o `program.mem` não vai para o git, por isso cada um
gera o seu):

```bash
python3 tools/assembler.py programs/test_cpu.asm -o programs/program.mem -l -
```

`-l -` mostra a listagem no ecrã. A RAM de dados não tem conteúdo inicial: os
programas escrevem os dados com `sw`.

### Programas (`programs/`)

| Ficheiro | Função |
|---|---|
| `test_cpu.asm` | Autoteste do CPU na placa: um teste por tipo de instrução (branches/jump, R-type, imediatos, shifts, memória, `jal`/`jr`) |
| `teste_cpu.asm` | Versão anterior do autoteste, com as 25 instruções |
| `test_soc.asm` | Autoteste do SoC: `jal` para o fim da IMEM, toda a RAM, descodificação de endereços, registo dos LEDs |
| `test_zybo_top.asm` | Contador nos LEDs a 0,5 s por passo (confirma relógio de 50 MHz, reset e pinos) |
| `test_zybo_top2.asm` | Um LED de cada vez, com funções (`jal`) e atrasos diferentes |
| `test_zybo.asm` | Contador rápido nos LEDs |
| `blink.asm` | Contador nos LEDs (cerca de 0,5 s por passo) |
| `timing.asm` | Usa as 25 instruções, para a análise de timing (WNS) com `soc` como topo |

Resultado dos autotestes nos LEDs:

| LEDs | Significado |
|---|---|
| Número do teste fixo | O programa bloqueou nesse teste |
| Número do teste a piscar com `0000` | O teste falhou |
| `1010` ↔ `0101` a alternar | Todos os testes passaram |

## Como usar

Em cada terminal novo, antes de usar as ferramentas do Vivado:

```bash
source /tools/Xilinx/Vivado/2024.2/settings64.sh
```

Recriar o projeto Vivado (a partir da raiz do repositório, com o `program.mem` já
gerado):

```bash
vivado -mode batch -nojournal -nolog -source scripts/create_project-1.tcl
```

`scripts/create_project-1.tcl` é a versão atual: põe `zybo_top` como topo de
síntese e `tb_soc` como topo de simulação, e acrescenta o `program.mem` e todos
os `.xdc` de `constraints/`. O `scripts/create_project.tcl` é a versão antiga
(topo `datapath`, sem constraints).

O projeto é criado em `build/vivado/mips.xpr`. Os ficheiros de `rtl/`, `sim/` e
`programs/program.mem` são referenciados no sítio (não copiados), por isso o que se
edita no editor é o que o Vivado sintetiza e simula. A pasta `build/` nunca é
enviada para o git.

Para correr outro testbench, muda o topo do fileset `sim_1` no Vivado ou no
script.

> **Nota:** os IPs `rf_dpram` (banco de registos) e `dist_mem_gen_0` (RAM de dados)
> são do Distributed Memory Generator. A configuração está em `ip/<nome>/<nome>.xci`
> e o script gera-os automaticamente. No `rf_dpram`, o Default Data tem de ficar a 0
> e não se pode carregar nenhum ficheiro COE: é isso que garante que `$0` lê zero.

### Mudar o programa da placa

A IMEM é uma ROM preenchida na **síntese** (`$readmemh`). Depois de gerar um novo
`program.mem` é preciso refazer a síntese, senão o bitstream fica com o programa
antigo:

1. Gerar o `program.mem` com o assembler.
2. Vivado → separador *Design Runs* → botão direito em `synth_1` → *Reset Runs*
   (ou, na consola Tcl, `reset_run synth_1`).
3. *Generate Bitstream* e programar a placa.

A síntese remove a lógica das instruções que o programa não usa; por isso a
análise de timing faz-se com `timing.asm`.

### Constraints (`constraints/`)

| Ficheiro | Uso |
|---|---|
| `zybo_z7_10.xdc` | Topo `zybo_top`: relógio de 125 MHz (K17), BTN0–BTN3, SW0–SW3, LD0–LD3 |
| `soc_time.xdc` | Só para análise de timing com `soc` como topo (relógio de 50 MHz); desativar quando o topo é `zybo_top` |

### Na placa

| Recurso | Pino | Função |
|---|---|---|
| Relógio | K17 | 125 MHz da placa → 50 MHz para o CPU |
| BTN0 | K18 | Reset |
| BTN1–BTN3 | P16, K19, Y16 | `GPIO_BTN` e fontes de interrupção |
| SW0–SW3 | G15, P15, W13, T16 | `GPIO_SW` |
| LD0–LD3 | M14, M15, G14, D18 | `GPIO_LED` |

### Convenções de código

- Verilog: um espaço entre tokens, sem alinhar colunas com espaços extra.
- Comentários no código em inglês.
- Programas de teste só com instruções reais (sem pseudo-instruções).

### Trabalhar a dois

O projeto Vivado **não** está no git: cada pessoa gera-o localmente com o
script, por isso aponta sempre para o seu próprio clone, esteja onde estiver no
disco. Para acrescentar um ficheiro, põe-no em `rtl/` (ou `sim/`, ou
`ip/<nome>/<nome>.xci`, ou `constraints/`), fecha o projeto no Vivado e volta a
correr o script. Ficheiros adicionados só pelo "Add Sources" do Vivado não chegam à
outra pessoa.

Para confirmar que o projeto local só usa ficheiros deste repositório:

```bash
scripts/check_xpr.sh
```

Depois de clonar, ativa uma vez o hook que impede commits de `build/`:

```bash
git config core.hooksPath .githooks
```
