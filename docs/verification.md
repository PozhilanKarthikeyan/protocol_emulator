# Verification Plan & Checklists

Test strategy and subsystem checklists for the design in [architecture.md](architecture.md).

---

## 1. Staged Plan

### Stage 1a — `4× SRAM` Macro Stub
Instantiate `4× RM_IHPSG13_1P_256x16_c2_bm_bist` with a minimal wrapper and Metal4 PDN stripe script (`ttihp-cmos5l-sram-example` pattern) via [../.github/workflows/gds.yaml](../.github/workflows/gds.yaml).  
*Checks:* macro placement, Metal4 power grid, DRC, LVS, and `precheck`.

### Stage 1b — One Real Core + One SRAM
Synthesize and run OpenSTA on `1` real `proto_core.sv` + `fifo.sv` + `crc16_serial.sv` + `1× RM_IHPSG13_1P_256x16_c2_bm_bist`.  
*Checks:* true per-core area (for `4×` scaling) and real `SRAM.A = pc_next` timing at **`20 ns` (50 MHz)** and **`16.67 ns` (60 MHz)** before freezing `CLKDIV = 1` cycle counts.

### Stage 2 — `cocotb` Unit & Multi-Core Protocol Tests (`test/`)
* Host bus, ISA opcodes `0000–1101`, and crossbar checklists (Sections 2–4 below).
* Edge cases: `OSR`/`ISR` saturation + `isr_ovf`, `PUSH` clear-on-completion, `WAIT` entry edge-latch, CRC direction & `crc_width ≤ 8` masking, `HALT` resume (`PC = k + 1` + 1-cycle fetch), `run_en = 0` vs. `core_rst`.
* **4 cores running simultaneously:** UART TX ↔ RX (back-to-back), SPI Mode 0 (`CLKDIV = 1` w/ hold tick & `≥ 2`), $\text{I}^2\text{C}$ Controller (pull-up model, ACK/NACK, clock stretching), and optional 10BASE-T TX at 60 MHz (preload, `TP_IDL`, multi-frame restart).

### Stage 3 — Independent Checks, Formal & Fuzzing
* **Independent `cocotb` BFMs:** Standard UART/SPI/$\text{I}^2\text{C}$ monitors/responders independent of `tools/sim_model.py`.
* **Formal assertions (SVA / SymbiYosys):**
  * Never assert host `imem_we[i]` or `imem_re[i]` while `run_en[i] == 1`
  * FIFO count stays within `0..FIFO_DEPTH`
  * Each physical output pin has at most one owner
  * `uio_oe == 8'b0` whenever `rst_n == 0`
* **Differential fuzzing:** Random valid programs run on both `tools/sim_model.py` and RTL, comparing pins, FIFOs, CRC, and `PC` every cycle.
* **Post-RTL-freeze flexibility test:** Write and run one unplanned protocol (e.g., PS/2 or JTAG) purely in assembly after freezing `src/`.

### Stage 4 — Gate-Level Simulation & Docs
Run `GATES=yes` via [../test/Makefile](../test/Makefile) / [../.github/workflows/gds.yaml](../.github/workflows/gds.yaml) (`WR_IMEM` → `RD_IMEM` + UART/SPI/$\text{I}^2\text{C}$ smoke tests), then update [info.md](info.md) and [../info.yaml](../info.yaml).

---

## 2. Host Interface Checklist
* [ ] `H_CS_N` deassertion resets partial dibits and partial instruction words without corrupting `imem`.
* [ ] `WR_IMEM` and `RD_IMEM` are blocked while the target core has `run_en == 1`.
* [ ] `WR_IMEM` → `RD_IMEM` matches across all 256 words on all 4 cores.
* [ ] `WR_CFG` → `RD_CFG` matches for all R/W registers (`core_rst` reads `0x00`).
* [ ] Skew test: `H_DIN[1:0]` updated before `H_STB` edge with arbitrary phase offset vs. `clk`.
* [ ] `ASIC_RDY` handles full/empty FIFO backpressure and idle RX IRQ.
* [ ] `uio_oe == 8'b0` on `rst_n == 0`.

---

## 3. Memory Integration Checklist
* [ ] Stage 1a LibreLane GDS/DRC/LVS passes with `4× RM_IHPSG13_1P_256x16_c2_bm_bist` + Metal4 PDN stripes.
* [ ] Behavioral SRAM wrapper matches 1-cycle synchronous read latency in RTL and gate-level simulation.

---

## 4. Execution & Crossbar Checklist
* [ ] Stage 1b OpenSTA confirms `SRAM.A = pc_next` closes at 50 MHz (`20 ns`) and checks 60 MHz (`16.67 ns`); otherwise switch to registered `IF → EX`.
* [ ] Taken `JMP`, not-taken `JMP`, `WAIT` stalls, and `HALT` resume have exact cycle counts.
* [ ] Crossbar prevents two cores from driving one pin; `uio_oe = 0` on reset; `uo_out[7:3]` drive `idle_val` when stopped or unowned.
* [ ] `run_en = 0` releases pins without overwriting the core's internal `p_oe` register.
* [ ] `sync_bypass[11:0]` toggles between 2-FF sync (`2 clk`) and direct sampling.
* [ ] `EVENT[7:0]` ops and ascending-core conflict priority match `tools/sim_model.py`.
