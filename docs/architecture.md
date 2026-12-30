# Protocol Emulator ASIC — Architecture

A software-defined protocol emulator targeting **Tiny Tapeout** (`ihp-sg13cmos5l`, `8x4` tiles). Instead of hardwired UART, SPI, and $\text{I}^2\text{C}$ blocks, four small programmable cores drive and sample external pins from firmware loaded after fabrication.

**At a glance**
* **4 independent cores** running a 16-bit instruction set at **50 MHz** (optional **60 MHz** for 10BASE-T TX).
* **Dedicated SRAM per core** (`256 × 16-bit`), plus `16`-byte TX/RX FIFOs and a 16-bit serial CRC/LFSR per core.
* **7 host pins** for the RP2350 demo board and **17 protocol pins** routed through a configurable crossbar.
* **Related docs:** [ISA & Register Map](isa_reference.md) · [Host Bus Protocol](host_bus_protocol.md) · [Example Programs](example_programs.md) · [Verification Plan](verification.md)

---

## 1. System Overview

![Top-Level Architecture](top_level_architecture.png)

A 7-pin host interface loads programs, writes configuration, and streams payload bytes into four independent cores. Each core owns its own instruction SRAM, TX/RX FIFOs, and CRC engine, so cores do not stall each other. All 17 protocol pins sit behind a shared crossbar that enforces single-owner output control and provides 2-FF input synchronization.

An 8-bit `EVENT[7:0]` register lets cores signal each other in one cycle when coordinating multi-core protocols.

---

## 2. Pin Allocation

Tiny Tapeout exposes 24 user pins. Seven are reserved for the host bus, leaving 17 for emulated protocols—including all eight bidirectional `uio` pins.

| Pins | Count | Direction | Function |
| :--- | :---: | :---: | :--- |
| `ui_in[1:0]` | 2 | Input | `H_DIN[1:0]` — host-to-ASIC data (2 bits per strobe edge) |
| `ui_in[2]` | 1 | Input | `H_STB` — dual-edge toggle strobe |
| `ui_in[3]` | 1 | Input | `H_CS_N` — active-low frame select (`1` resets framing) |
| `uo_out[1:0]` | 2 | Output | `H_DOUT[1:0]` — ASIC-to-host data |
| `uo_out[2]` | 1 | Output | `ASIC_RDY` — FIFO flow control when active; RX IRQ when idle |
| `uio[7:0]` | 8 | Bidir | Protocol pins (`uio_oe = 0` on reset) |
| `ui_in[7:4]` | 4 | Input | Protocol input pins |
| `uo_out[7:3]` | 5 | Output | Protocol output pins |

* **Why a toggle-strobe bus?** Tiny Tapeout's default PWM clock and external oscillators are not phase-locked to `ui_in`. Passing `H_DIN`, `H_STB`, and `H_CS_N` through 2-FF synchronizers keeps the whole chip in one `clk` domain.
* **Throughput:** Half-duplex per transaction (one command per `H_CS_N` frame). At 50 MHz, writes reach up to **33.3 Mbps** and reads reach about **25 Mbps**.
* **Board wiring:** Check exact RP2350 GPIO assignments against the `TinyTapeout/tt-demo-pcb` ETR schematic when writing the host loader.

Details on opcodes, packet format, and worked waveforms live in **[host_bus_protocol.md](host_bus_protocol.md)**.

---

## 3. Memory

Each core uses two kinds of storage matched to how it is accessed:

* **Instruction memory (4× `RM_IHPSG13_1P_256x16_c2_bm_bist`):**
  One 256 × 16-bit single-port SRAM macro per core (**1,024 instructions / 2 KB total**). Giving each core its own macro avoids single-port contention so all four cores can fetch every cycle.
  * Raw macro size is `236.8 × 118.78 µm` (`112,508 µm²` total for four macros); full chip utilization will be reported after synthesis and place-and-route.
  * Keep macros unrotated (`N`/`FN`/`FS`/`S`) so their vertical Metal4 power columns align with the CMOS5L PDN grid (`ttihp-cmos5l-sram-example` pattern), placed two on the left edge and two on the right.
* **TX / RX FIFOs (flip-flops, `FIFO_DEPTH = 16`):**
  16-byte TX and 16-byte RX queues per core (128 bytes total). Flip-flops allow simultaneous host and core access, hold a full $\text{I}^2\text{C}$ transfer or Low-Speed USB packet (11–12 bytes), and absorb over 10 µs of host latency at 10BASE-T or 12.5 MHz SPI rates.
* **Core working state (flip-flops):** `PC`, `OSR`, `ISR`, `X`, `Y`, timers, and CRC registers.

---

## 4. Inside One Core

![Single-Core Datapath](core_datapath.png)

* **Lookahead fetch:** Driving `SRAM.A` directly from `pc_next` lets `SRAM.rdata` act as the instruction register. After a 1-cycle start-up fetch when `run_en` goes `0 → 1`, sequential instructions and `JMP` (taken or not taken) run in **1 tick** with no branch bubble. If Stage 1b OpenSTA misses timing at 50 MHz, the fallback is a registered 2-stage `IF → EX` pipeline.
* **Shift registers & counters:** `OSR` (TX), `ISR` (RX), `X`, `Y`, and all FIFO entries are 8 bits wide. `PULL` and `PUSH` are explicit (no autopull/autopush).
* **Optional 1-bit `side-set`:** Toggles one configured logical pin (`cfg_sideset_pin`) on the same tick as pin/data ops—useful for driving `SCLK` alongside `MOSI`/`MISO`.
* **Per-core 16-bit serial CRC/LFSR:** Runs 1 bit per active shift tick on `OUT p_out_ser` and `IN p_in_ser` with programmable polynomial, seed, width (`1..16`), and direction (`MSB-first` or `LSB-first`).

---

## 5. Pin Crossbar & Synchronization

* **4 logical pins per core:** Each core operates on `p_in[3:0]`, `p_out[3:0]`, and `p_oe[3:0]`, independent of physical pin placement.
* **Single-owner outputs:** Each of the **13** output/bidir pins (`uio[7:0]`, `uo_out[7:3]`) picks one `{owner_core, core_pin}` plus `drive_en` (defaults to `0`). Output enable is gated with `run_en[owner_core]`, so stopping a core releases its pins immediately without overwriting `p_oe`.
* **Safe idle state on `uo_out[7:3]`:** Because dedicated output pins cannot go Hi-Z, each drives `p_out` only when `drive_en && run_en[owner_core] && core_p_oe`; otherwise it drives a configurable `idle_val` bit (e.g., `1` for UART TX or active-low `CS_N`). `uio[7:0]` go true Hi-Z when disabled.
* **Input synchronization:** Each of the **12** physical inputs (`uio_in[7:0]`, `ui_in[7:4]`) passes through a 2-FF synchronizer (`2 clk` latency), with a per-pin `sync_bypass` bit when lower latency is needed.

---

## 6. Instruction Set Overview

All instructions are **16 bits** wide (`[15:12]` = opcode). Timing is fixed-cycle per tick, scaled by a per-core `CLKDIV` prescaler and optional inline delay (`0..7` ticks).

| Group | Mnemonics | Purpose |
| :--- | :--- | :--- |
| **Flow Control** | `JMP`, `DELAY`, `HALT` | Conditional 1-tick branches (`0..255`), waits up to 2,048 ticks, firmware stop |
| **Pin I/O** | `OUT`, `IN`, `SET` | Parallel (1 tick) or serial (1 bit/tick) pin shifts, plus direct pin/OE writes |
| **Wait & Sync** | `WAIT`, `EVT` | Stall on pin level/edge or `EVENT[0..7]`; set/clear/toggle/pulse events |
| **FIFOs & Moves** | `PULL`, `PUSH`, `MOV`, `LDI` | Move bytes between FIFOs, `OSR`/`ISR`, `X`/`Y`, and pins; 8-bit immediates |
| **Math & CRC** | `ALU`, `CRC` | 12 8-bit ALU ops on `X`/`Y`; init, enable, feed, and read the 16-bit CRC/LFSR |

For exact bit encodings, edge-case rules, and byte-level `WR_CFG` / `RD_CFG` / `RD_STATUS` register maps, see **[isa_reference.md](isa_reference.md)**.

---

## 7. Clock, Toolchain & Module Layout

**Clock:** Sign-off target is **50 MHz** (`CLOCK_PERIOD: 20` ns in [../src/config.json](../src/config.json)).  
10BASE-T TX requires **60 MHz** (e.g., RP2350 sysclk at `120 MHz` divided by 2); switch sign-off to `16.67 ns` only if Stage 1b OpenSTA passes.

| Component | Purpose |
| :--- | :--- |
| `tools/isa.yaml` + `tools/gen_isa.py` | Single source of truth generating `src/isa_pkg.sv` and Python constants |
| `tools/asm.py` | Assembler with static range/syntax checks and hex/binary output |
| `tools/sim_model.py` | Cycle-accurate Python golden model for differential testing |
| `host/` | RP2350 PIO loader for firmware upload, readback verify, and FIFO streaming |

**Planned `src/` modules** *(remove once implemented)*: `project.sv`, `host_bus.sv`, `crossbar.sv`, `proto_core.sv`, `fifo.sv`, `crc16_serial.sv`, and generated `isa_pkg.sv`.
