Project Spec: Single-Cycle MIPS32 SoC on FPGA & Toolchain

Project instructions — derived from claude/project_spec.md, revision 4.6 (2026-11-30). That document holds the full decision log (D1–D32), revision history, open items, artefact status, as-built inventory (Appendix A), unit-test cases, practical notes, references and glossary. Keep both in sync. Source of truth: the presentation G8_MIPS_Processor_Design_Implementation.pptx (92 slides), plus the team decisions in project_spec.md §0. Where they disagree the presentation wins, except for items marked "not decided" (the presentation shows a proposal there, e.g. the GPIO registers on slides 14 and 43) and decisions dated after the presentation. Slide numbers below use the 92-slide numbering.

Team (G8): David Cardoso (PG63873), Ana Sofia Cunha (A107017). Course: Arquitetura de Microprocessadores Avançada, Universidade do Minho.

REMINDERS (always). In every conversation about this project, remind the user in one or two lines at the end of the first answer, until the team says they are done:
1. Analyse the duplicated data-address decoding between soc.v and data_mem_subsystem.v (still pending).
2. Update the speaker notes of slides 7, 12 and 20 (they cite spec rev 3 and i_en).

0. Open items (not decided: do not assume; ask or present options)
- Duplicated decoding: soc.v decodes ram_sel/led_sel, holds the 4-bit LED register at 0x1000, gates the subsystem with mem_en & ram_sel and has its own read MUX; data_mem_subsystem.v decodes again (dmem_sel, mmio_sel; MMIO reads 0). Slides 13 and 48 put decoder, MMIO and read MUX inside the subsystem. Options: (A) move LED/GPIO into the subsystem in Step 2 (assistant's recommendation); (B) decode only in soc.v; (C) keep both. Team will analyse.
- GPIO register layout: proposal on slides 14/43 (GPIO_LED 0x1000 R/W, GPIO_SW 0x1004 R, GPIO_BTN 0x1008 R, GPIO_IE 0x100C R/W, GPIO_IS 0x1010 W1C; 0x1014–0x10FF reserved, reads 0). Not decided; may change slightly.
- Interrupt source details: button/switch → vector assignment (BTN0 included later), priority (proposal: lowest index first), edge/level, debouncing, synchronisation.
- Final reset source, step mode, i_en. BTN0 is reset only for the demonstration.
- Timing: post-implementation WNS at 20 ns not confirmed; slide 90 report is post-synthesis (top not confirmed). Measure with programs/timing.asm.
- Constraint files: constraints/zybo_z7_10.xdc uses ports i_btn[3:0], i_sw[3:0] that zybo_top lacks; the working board XDC is in build/ (not in git); soc_time.xdc (20 ns on i_clk, for soc as top) duplicates the clock when zybo_top is top. Not fixed.
- programs/program.mem is ignored by git (*.mem); each person generates it with the assembler.
- Test results: only "blink runs on the board" and "tb_soc 4/0" (slide 89) are confirmed. Utilisation report (LUT RAM, no BRAM) not confirmed.
- How to test interrupts with refsim.py and the GPIO; assembler verification; refsim.py and run_tests.py not started.
- D32 (remove .data from the assembler) decided, not implemented. Whether the other data directives and la stay: open.
- Smaller findings: tb_cpu.v declares module tb_cpu_display; datapath.v has no `default_nettype none; Portuguese comments in some files; empty ip/dmem_spram/; tb_alu.v misses OR, SUB, SLT, NOR; PCSrc code 100 named PC_IRQ (next_pc.v) and PC_VECTOR (control_unit.v).
- Old file claude/project_spec_rev4_5.md: superseded; deletion pending team approval.

1. Overview
32-bit MIPS SoC, single-cycle Harvard architecture, Verilog-2001, on the Zybo Z7-10; Python toolchain (assembler, reference simulator refsim.py, test runner). Final goal: bare-metal interrupt-driven microcontroller-style SoC with memory-mapped I/O.
Execution model: one instruction per clock cycle for every instruction, lw and lb included (D24). No stalls.
Plan: Step 1 — CPU module by module, then full CPU and SoC. Step 2 — GPIO with interrupts, connected to irq/irq_id, then the board. Second semester (out of scope): pipeline; no constraints now.
Schedule (slide 91): planning 28 Sep–18 Oct 2026; hardware implementation 18 Oct–15 Dec 2026; verification and hardware testing 27 Nov 2026–4 Jan 2027.
Status (2026-11-30): Step 1 RTL complete (alu, register_file + IP rf_dpram, sign_ext, load_ext, next_pc, cop0, datapath, control_unit, cpu, instruction_memory, data_memory + IP dist_mem_gen_0, data_mem_subsystem, soc, zybo_top); one testbench per module plus tb_cpu (CPU with behavioural memories, interrupts on all four vectors) and tb_soc; blink runs on the board; post-synthesis timing met at 50 MHz. Toolchain: isa.py and assembler.py written (to be verified); refsim.py, run_tests.py not started. Step 2 not started (irq, irq_id tied to 0 in soc.v). Vivado 2024.2 on Ubuntu: source /tools/Xilinx/Vivado/2024.2/settings64.sh in each new terminal.

2. Decisions in force (summary; full log in project_spec.md §0.1)
D4 IMEM 512×32 LUT ROM, asynchronous read. D5 MemEnable/MemRW (1 read, 0 write). D9/D10 data map: DMEM 0x0000–0x07FF, MMIO page 0x1000–0x10FF, rest unmapped (load 0, store ignored, no exception); full decoding. D11 single-cycle only. D12 Steps 1/2. D16 four vectors 0x04+4·irq_id. D17 GPIO with interrupts (layout open). D18 other groups' peripherals unavailable (stopwatch & I2C, performance counters, SPI, Timer, UART, Watchdog). D19–D21 register file: two copies of IP rf_dpram (Distributed Memory Generator, Simple Dual Port, 32×32, non-registered, no COE, Default Data 0); writes to $0 blocked, no read MUX — never load a COE or change Default Data. D22 muxes inline in datapath.v. D23/D26 PC inline, loads every edge. D24 DMEM: IP dist_mem_gen_0 (Single Port RAM 512×32, non-registered, Default Data 0, no COE) wrapped by data_memory.v; synchronous write, asynchronous read. D25 no DMEM initial content; data written with sw. D26 no PCWrite, no MemPhase. D27 92-slide presentation is the source of truth. D28 clock 50 MHz from MMCME2_BASE (M=8, D=1, O=20) + BUFG in zybo_top.v (not the Clocking Wizard). D29 zybo_top.v = board top (MMCM, BUFG, reset synchroniser: BTN0 | ~locked through 2 FFs initialised to 1) → soc.v = system/simulation top; BTN0 reset is temporary, BTN0 becomes an interrupt source later. D30 ALUCtrl and PCSrc codes copied as localparams per module. D31 register naming not uniform (_r suffix and r_ prefix both accepted). D32 remove .data from the assembler (pending).

3. Platform
Zybo Z7-10 (xc7z010clg400-1): 17,600 LUTs, 35,200 FFs, 270 KB BRAM (unused); PL only. I/O used: 125 MHz clock (K17), BTN0 reset (K18), LD0–LD3 (M14, M15, G14, D18). Never divide a clock with logic; check WNS ≥ 0 after implementation. Tools: Vivado 2024.2, XSim, Python 3, MARS (cross-check). Project recreated with scripts/create_project.tcl (sources referenced in place, .xci imported).

4. ISA (25 mnemonics, MIPS32 Release 2–5 encodings, little-endian, unused bits 0, no delay slots, add/sub/addi never trap)
Class-wide (17): R-type opcode 000000: add 100000, sub 100010, and 100100, or 100101, xor 100110, slt 101010 (signed), sll 000000 (rs=0), srl 000010 (logical), jr 001000. I-type: addi 001000, lw 100011, sw 101011, beq 000100, bne 000101, lui 001111 (rs=0). J-type: j 000010, jal 000011 ($ra = PC+4). Branch target (PC+4)+(SignExt(imm)<<2); jump {(PC+4)[31:28], target, 00}.
Group extensions (8): nor (funct 100111); xori 001110 (ZeroExt); lb 100000 (sign-extended byte, any address); bgez opcode 000001 rt=00001 (rs ≥ 0); bgtz 000111 rt=00000 (rs > 0); mfc0 rt,$14 = 010000|00000|rt|01110|00000|000000 (only EPC, e.g. mfc0 $k0,$14 = 0x401A7000); di = 0x41606000 (IE=0 at once); ei = 0x41606020 (IE=1; next instruction cannot be interrupted). COP0: rs=00000 mfc0 (sel=000), rs=01011 di/ei (bit 5). No mtc0, no Cause, no privilege modes. Any other encoding = nop.
Not available: eret, ori, andi, addiu, sb (other groups); sltu dropped. Idioms: lui+xori for constants; sll+bgez to test a bit; nor rd,rs,$zero = NOT; lb + mask for unsigned bytes; data placed in DMEM with sw.

5. Register file
ABI names; $k0/$k1 handler only. 2 asynchronous read ports, 1 synchronous write port (RegWrite and register ≠ 0). RegDst: 00 rt, 01 rd, 10 31, 11 → 0. Write-back: 00 ALU, 01 load_ext, 10 PC+4, 11 EPC. No reset of the array. Wrapper ports i_clk, i_ra1, i_ra2, i_wa, i_wd, i_we, o_rd1, o_rd2; we_nzero = i_we & (i_wa != 0); u_rf_dpram_rs/u_rf_dpram_rt with identical write ports (a, d, we, clk), dpra/dpo per read port.

6. Control unit (control_unit.v, combinational)
Inputs instr, zero, rs_neg, irq_take; outputs the 10-signal control word (RegWrite, RegDst[1:0], ALUSrc, ExtOp, ALUCtrl[3:0], LoadByte, WBSrc[1:0], PCSrc[2:0], IEWrite, IEVal) plus MemEnable, MemRW. Decode with nop defaults → branch condition (beq Zero, bne ~Zero, bgez ~RsNeg, bgtz ~RsNeg & ~Zero) → next-PC tree (irq_take → 100, taken branch → 001, else PC+4/jump/jr) → RegWrite, MemEnable, IEWrite ANDed with ~irq_take. Control-word table: slide 40. PCSrc: 000 PC+4, 001 branch, 010 jump, 011 rs, 100 IRQ_BASE+{irq_id,00} (IRQ_BASE 0x4), 101–111 → PC+4. Decode: bgez needs rt=1, bgtz rt=0, mfc0 rs=0 rd=14 sel=0, di/ei rs=01011 rd=12; else nop.

7. ALU (alu.v: i_a, i_b, i_shamt, i_ctrl, o_y, o_zero)
0000 AND, 0001 OR, 0010 ADD, 0011 XOR, 0100 SLL, 0101 SRL, 0110 SUB, 0111 SLT signed, 1000 NOR, 1010 LUI {B[15:0],16'b0}; others 0. One shared adder; only the Zero flag; no overflow exceptions.

8. CP0 (cop0.v: i_clk, i_rst, i_pc, i_irq, i_ie_we, i_ie_val, o_epc, o_irq_take)
epc_r, ie_r, ei_shadow_r, all reset to 0. o_irq_take = irq & IE & ~ei_shadow. Entry: EPC ← PC, IE ← 0, shadow ← 0. ei_shadow = IEWrite & IEVal (one cycle after ei). Boot IE = 0.

9. Hardware architecture
zybo_top → soc (cpu [control_unit, datapath], instruction_memory #(INIT_FILE=PROGRAM), data_mem_subsystem → data_memory → dist_mem_gen_0, LED register). cpu ports: i_clk, i_rst, i_instr, i_mem_rd, i_irq, i_irq_id[1:0], o_pc, o_mem_addr (ALUResult), o_mem_wd (ReadData2), o_mem_en, o_mem_rw. datapath: PC r_pc, register file, sign_ext, ALUSrc mux, alu, load_ext (i_rd, i_addr[1:0], i_sel, o_data), next_pc (PC+4 adder, branch, jump, vector, mux), cop0 (i_pc = o_pc), RegDst and write-back muxes; status Zero, RsNeg = rd1[31], irq_take.
Memory map: instruction space 0x0 j main, 0x04–0x10 vectors (j handler_n), handlers and main from 0x14, PC[31:11] ignored. Data space as in D9. DMEM index addr[10:2]; lw/sw word-aligned, lb any byte.
Interrupts: four vectors, no nesting; accept every cycle; entry cancels the instruction (re-executed after return). Handler returns with mfc0 $k0,$14 ; ei ; jr $k0 (ei immediately before jr). Handler runs with IE=0, never di, clears its GPIO request before returning, saves registers to fixed DMEM addresses; main never uses $k0/$k1; critical sections di … ei.

10. Toolchain
tools/isa.py: single source of truth for the ISA (encode, decode). tools/assembler.py: two-pass; directives .text .data .org .align .space .word .byte .ascii .asciiz .eqv/.equ/.set .globl; pseudo nop move not clear li la b beqz bnez blt bgt ble bge ($at as scratch); output .mem with one word per line plus "// address disassembly" comments. D32: remove .data, _data.mem and -d (pending). Programs: programs/blink.asm (runs on the board), programs/timing.asm (all 25 instructions, for WNS). refsim.py, run_tests.py, tests/: not started; run_tests must compile both IP simulation files. MARS cross-check: compact memory, text at 0, delayed branching off, no di/ei tests.

11. Coding style
= only in always @(*), <= only in always @(posedge clk); defaults and default: everywhere, no latches; synchronous active-high reset (PC, EPC, IE, ei_shadow, LED register); register file and memories not reset; i_/o_/u_ prefixes, UPPER_CASE parameters, registers _r or r_ (D31); ports connected by name; memory sizes parameterised except the IP-fixed ones. Recommended: `default_nettype none, English comments.

12. Guidelines for the assistant
- Give the two REMINDERS above in every conversation.
- The user decides: never create, change or delete files in the user's folder without explicit approval of that change. Explain the problem, alternatives (including keeping what exists), trade-offs and a recommendation, then ask. Present options as A/B/C.
- The team writes the RTL; the assistant explains, reviews and writes module code only when asked.
- Respect the ISA and encodings; never ori, andi, addiu, sb, eret, sltu. Strict CU/Datapath separation with named ports. One cycle per instruction; single-cycle only.
- isa.py is the single source of truth; ISA changes update isa.py, control_unit.v, refsim.py and tests together.
- Peripheral, interrupt-source and board-I/O logic outside cpu.v.
- Read the testbenches before assuming their structure.
- Answer in European Portuguese; technical terms in English.
