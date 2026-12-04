# MIPS32 em Verilog — Zybo Z7-10

*Arquitetura de Microprocessadores Avançada*, Universidade do Minho.
David Cardoso · Ana Sofia Cunha

Processador MIPS de 32 bits **single-cycle** (arquitetura Harvard) em Verilog-2001,
desenvolvido bloco a bloco para a placa Zybo Z7-10 (Zynq-7010, `xc7z010clg400-1`,
só a lógica programável). Executa 25 instruções (17 comuns à turma + 8 do grupo),
**todas num único ciclo de relógio**, incluindo `lw` e `lb`. Suporta interrupções
através de um coprocessador 0 simplificado (EPC, enable de interrupções, `ei`/`di`)
com quatro vetores (`0x04 + 4·irq_id`).

Estado (2026-11-30): CPU, memórias e SoC implementados e com testbenches; o
programa `blink` corre na placa. Os periféricos com interrupções (GPIO) são o passo
seguinte.

## Estrutura do repositório

| Pasta | Conteúdo |
|---|---|
| `rtl/` | Módulos sintetizáveis |
| `sim/` | Testbenches (`tb_<módulo>.v`) |
| `ip/` | Configuração dos IPs Vivado (só o `.xci`; o resto é gerado) |
| `programs/` | Programas em assembly (`.asm`) e o `program.mem` carregado na IMEM |
| `tools/` | Assembler em Python |
| `constraints/` | Ficheiros `.xdc` |
| `scripts/` | `create_project.tcl`, que recria o projeto Vivado; `check_xpr.sh` |
| `.githooks/` | Hook de pre-commit (ver abaixo) |

### Hierarquia (`rtl/`)

```
zybo_top            topo da placa: MMCM 125 → 50 MHz, BUFG, sincronizador de reset
└── soc             sistema (topo de simulação do tb_soc)
    ├── cpu
    │   ├── control_unit
    │   └── datapath  (register_file, sign_ext, alu, load_ext, next_pc, cop0)
    ├── instruction_memory
    ├── data_mem_subsystem → data_memory
    └── registo dos LEDs (0x0000_1000)
```

| Ficheiro | Função |
|---|---|
| `zybo_top.v` | Topo da placa: gera o relógio de 50 MHz (`MMCME2_BASE` + `BUFG`) e sincroniza o reset (BTN0, por agora) |
| `soc.v` | Liga CPU, memória de instruções, subsistema de memória de dados e o registo dos LEDs |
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
| `data_mem_subsystem.v` | Descodificação de endereços, gate de escrita da RAM e MUX de leitura |

### Mapa de memória (Harvard)

| Espaço | Endereços | Conteúdo |
|---|---|---|
| Instruções | `0x0000` | reset: `j main` |
| Instruções | `0x0004`–`0x0010` | vetores de interrupção 0–3 (`j handler_n`) |
| Instruções | `0x0014`–`0x07FF` | handlers e `main` |
| Dados | `0x0000`–`0x07FF` | RAM de dados (começa a zero; não tem conteúdo inicial) |
| Dados | `0x1000` | registo dos LEDs (4 bits, leitura e escrita) |
| Dados | resto | não mapeado: leitura devolve 0, escrita ignorada |

### Testbenches (`sim/`)

Um por módulo: `tb_alu.v`, `tb_register_file.v`, `tb_sign_ext.v`, `tb_load_ext.v`,
`tb_next_pc.v`, `tb_cop0.v`, `tb_datapath.v`, `tb_control_unit.v`,
`tb_instruction_memory.v` (+ `tb_instruction_memory.mem`), `tb_data_memory.v`,
`tb_data_mem_subsystem.v`. Integração:

- `tb_cpu.v` — CPU com memórias comportamentais no próprio testbench; programa de
  teste com todas as instruções e interrupções nos quatro vetores; resultados
  verificados na memória de dados.
- `tb_soc.v` — SoC completo; verifica as escritas nos LEDs e mostra PC, instrução,
  escritas em registos e acessos à memória em cada ciclo.

### Assembler (`tools/`)

| Ficheiro | Função |
|---|---|
| `isa.py` | Definição da ISA: registos, campos, tabela de instruções, `encode()` e `decode()` |
| `assembler.py` | Assembler de duas passagens: `.asm` → `.mem` (formato `$readmemh`) |

Gerar o programa da IMEM (o `program.mem` não vai para o git, por isso cada um
gera o seu):

```bash
python3 tools/assembler.py programs/blink.asm -o programs/program.mem -l -
```

`-l -` mostra a listagem no ecrã. A RAM de dados não tem conteúdo inicial: os
programas escrevem os dados com `sw`.

### Programas (`programs/`)

| Ficheiro | Função |
|---|---|
| `blink.asm` | Contador nos LEDs LD0–LD3 (cerca de 0,5 s por passo a 50 MHz) |
| `timing.asm` | Usa as 25 instruções, para a análise de timing (WNS) com `soc` como topo |

## Como usar

Em cada terminal novo, antes de usar as ferramentas do Vivado:

```bash
source /tools/Xilinx/Vivado/2024.2/settings64.sh
```

Recriar o projeto Vivado (a partir da raiz do repositório, com o `program.mem` já
gerado):

```bash
vivado -mode batch -nojournal -nolog -source scripts/create_project.tcl
```

O projeto é criado em `build/vivado/mips.xpr`. Os ficheiros de `rtl/`, `sim/` e
`programs/program.mem` são referenciados no sítio (não copiados), por isso o que se
edita no editor é o que o Vivado sintetiza e simula. A pasta `build/` nunca é
enviada para o git.

O topo de síntese é `zybo_top` e o topo de simulação é `tb_soc`; para correr outro
testbench, muda o topo do fileset `sim_1` no Vivado ou no script.

> **Nota:** os IPs `rf_dpram` (banco de registos) e `dist_mem_gen_0` (RAM de dados)
> são do Distributed Memory Generator. A configuração está em `ip/<nome>/<nome>.xci`
> e o script gera-os automaticamente. No `rf_dpram`, o Default Data tem de ficar a 0
> e não se pode carregar nenhum ficheiro COE: é isso que garante que `$0` lê zero.

### Na placa

- Relógio: 125 MHz da placa → 50 MHz para o CPU.
- BTN0: reset (só para a demonstração; mais tarde passa a ser fonte de interrupção).
- LD0–LD3: registo dos LEDs em `0x0000_1000`.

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
