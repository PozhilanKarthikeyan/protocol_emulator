# ISA & Register Map Reference

Bit-level encoding tables, behavioral rules, and register addresses for the architecture described in [architecture.md](architecture.md).

---

## 1. Opcode Table (`[15:0]`)

Bits `[15:12]` hold the 4-bit opcode. On instructions with `side` and `dly`, bit `[11]` is the 1-bit `side-set` value and bits `[10:8]` hold the inline delay (`0..7` extra ticks, keeping `side` held).

| Opcode | Mnemonic | Fields (`[11:0]`) | Action |
| :---: | :--- | :--- | :--- |
| `0000` | **`JMP`** | `cond[11:8]`, `target[7:0]` | 1-tick jump to `0..255` (`side` holds; no `dly`) |
| `0001` | **`OUT`** | `side[11]`, `dly[10:8]`, `dst[7:5]`, `cnt[4:2]`, `pin[1:0]` | Shift `cnt+1` (`1..8`) bits out of `OSR` |
| `0010` | **`IN`** | `side[11]`, `dly[10:8]`, `src[7:5]`, `cnt[4:2]`, `pin[1:0]` | Shift `cnt+1` (`1..8`) bits into `ISR` |
| `0011` | **`SET`** | `side[11]`, `dly[10:8]`, `dst[7:5]`, `imm[4:0]` | Write 5-bit immediate (`0..31`) to pins, `X`, or `Y` |
| `0100` | **`WAIT`** | `side[11]`, `dly[10:8]`, `mode[7:6]`, `pol[5]`, `rsv[4:3]`, `idx[2:0]` | Stall until pin level, pin edge, or `EVENT[idx]` matches |
| `0101` | **`PUSH`** | `side[11]`, `dly[10:8]`, `if_full[7]`, `blk[6]`, `rsv[5:0]` | Push `ISR` to RX FIFO (`if_full` checks `isr_cnt == 8`) |
| `0110` | **`PULL`** | `side[11]`, `dly[10:8]`, `if_empty[7]`, `blk[6]`, `rsv[5:0]` | Pull TX FIFO to `OSR` (non-blocking & empty copies `X → OSR`) |
| `0111` | **`MOV`** | `side[11]`, `dly[10:8]`, `dst[7:5]`, `op[4:3]`, `src[2:0]` | Copy, invert (`~`), or 8-bit bit-reverse |
| `1000` | **`LDI`** | `dst[11:10]`, `rsv[9]`, `sel[8]`, `imm[7:0]` | Load 8-bit immediate (`0..255`) (`side` holds; no `dly`) |
| `1001` | **`ALU`** | `op[11:8]`, `dst[7]`, `is_imm[6]`, `src_or_imm[5:0]` | 8-bit ALU op on `X` or `Y` (`side` holds; no `dly`) |
| `1010` | **`EVT`** | `side[11]`, `dly[10:8]`, `op[7:5]`, `rsv[4:3]`, `idx[2:0]` | `SET`, `CLR`, `TOGGLE`, or 1-tick `PULSE` on `EVENT[0..7]` |
| `1011` | **`CRC`** | `side[11]`, `dly[10:8]`, `op[7:5]`, `rsv[4:3]`, `idx[2:0]` | Control or read the per-core 16-bit CRC/LFSR |
| `1100` | **`DELAY`** | `side[11]`, `dly[10:0]` | Wait `1 + dly` ticks (`1..2048`), holding `side` |
| `1101` | **`HALT`** | `side[11]`, `code[10:0]` | Clear `run_en[i]`, set `halted[i]`, set `PC <= (k + 1) mod 256` |
| `1110–1111` | — | — | Reserved |

---

## 2. Sub-Field Encodings

### `JMP` Conditions (`cond[11:8]`)

| Code | Cond | Meaning | Code | Cond | Meaning |
| :---: | :--- | :--- | :---: | :--- | :--- |
| `0000` | `ALWAYS` | Unconditional | `0111` | `PIN==0` | Logical `cfg_jmp_pin[1:0]` low |
| `0001` | `!X` | `X == 0` | `1000` | `!OSRE` | `osr_cnt != 0` |
| `0010` | `X--` | Branch if pre-dec `X != 0`; always dec | `1001` | `EVT==1` | `EVENT[cfg_jmp_evt[2:0]]` high |
| `0011` | `!Y` | `Y == 0` | `1010` | `EVT==0` | `EVENT[cfg_jmp_evt[2:0]]` low |
| `0100` | `Y--` | Branch if pre-dec `Y != 0`; always dec | `1011` | `RX_NFULL` | `!rx_fifo_full` |
| `0101` | `X!=Y` | Full 8-bit compare | `1100` | `TX_NEMPTY` | `!tx_fifo_empty` |
| `0110` | `PIN==1` | Logical `cfg_jmp_pin[1:0]` high | `1101–1111` | — | Reserved |

### `OUT dst[7:5]` & `IN src[7:5]`

| Code | `OUT dst` | `IN src` |
| :---: | :--- | :--- |
| `000` | `p_out` (parallel, 1 tick) | `p_in` (parallel, 1 tick) |
| `001` | `p_oe` (parallel, 1 tick) | `p_in_ser` (1 bit/tick on `pin[1:0]`, `cnt+1` ticks) |
| `010` | `p_out_ser` (1 bit/tick on `pin[1:0]`, `cnt+1` ticks) | `X` |
| `011` | `X` | `Y` |
| `100` | `Y` | `OSR` |
| `101` | `NULL` (discard) | `CRC_LO` |
| `110` | `CRC` (serial feed only, `cnt+1` ticks) | `CRC_HI` |
| `111` | Reserved | `ZERO` |

### `SET dst[7:5]`

| Code | Target | Effect |
| :---: | :--- | :--- |
| `000` | `p_out_mask` | `p_out[3:0] <= imm[3:0]` |
| `001` | `p_oe_mask` | `p_oe[3:0] <= imm[3:0]` |
| `010` | `p_out_bit` | `p_out[imm[2:1]] <= imm[0]` |
| `011` | `p_oe_bit` | `p_oe[imm[2:1]] <= imm[0]` |
| `100` | `X` | `X <= {3'b000, imm[4:0]}` (`0..31`) |
| `101` | `Y` | `Y <= {3'b000, imm[4:0]}` (`0..31`) |
| `110–111` | — | Reserved *(use `LDI` for `32..255`)* |

### `WAIT mode[7:6]`

| Code | Mode | Notes |
| :---: | :--- | :--- |
| `00` | `PIN` level | `pol`: `1`=high, `0`=low; uses `idx[1:0]` (`idx[2]` ignored) |
| `01` | `PIN` edge | `pol`: `1`=rising, `0`=falling; latches initial level on tick 1; uses `idx[1:0]` |
| `10` | `EVENT` level | `pol`: `1`=high, `0`=low; `idx[2:0]` selects `EVENT[0..7]` |
| `11` | — | Reserved |

### `MOV` (`dst[7:5]`, `op[4:3]`, `src[2:0]`)

| Code | `dst[7:5]` | `src[2:0]` | `op[4:3]` |
| :---: | :--- | :--- | :--- |
| `000` | `p_out` | `p_in` | `copy` |
| `001` | `p_oe` | `p_out` *(readback)* | `~inv` |
| `010` | `X` | `X` | 8-bit `bitrev` |
| `011` | `Y` | `Y` | Reserved |
| `100` | `OSR` | `OSR` | — |
| `101` | `ISR` | `ISR` | — |
| `110` | Reserved | `p_oe` *(readback)* | — |
| `111` | `NULL` | `ZERO` | — |

### `LDI` (`dst[11:10]`, `sel[8]`)

| `dst` | Target |
| :---: | :--- |
| `00` | `X <= imm[7:0]` |
| `01` | `Y <= imm[7:0]` |
| `10` | `OSR <= imm[7:0]` |
| `11` | `p_out[3:0]` if `sel=0`, `p_oe[3:0]` if `sel=1` (`imm[3:0]`) |

### `ALU` (`op[11:8]`, `dst[7]`, `is_imm[6]`, `src_or_imm[5:0]`)

`dst`: `0`=`X`, `1`=`Y`.  
When `is_imm = 1`, operand is 6-bit unsigned `src_or_imm[5:0]` (`0..63`).  
When `is_imm = 0`, `src_or_imm[2:0]` selects `X`, `Y`, `OSR`, `ISR`, `p_in`, `CRC_LO`, `CRC_HI`, `ZERO`.

| Code | Op | Code | Op | Code | Op |
| :---: | :--- | :---: | :--- | :---: | :--- |
| `0000` | `ADD` | `0101` | `INC` | `1010` | `ROR` *(8-bit)* |
| `0001` | `SUB` | `0110` | `DEC` | `1011` | `NOT` |
| `0010` | `AND` | `0111` | `SHL` | `1100–1111` | Reserved |
| `0011` | `OR` | `1000` | `SHR` | | |
| `0100` | `XOR` | `1001` | `ROL` *(8-bit)* | | |

Shifts and 8-bit rotates use `src_or_imm[2:0]` (`reg_val[2:0]` when `is_imm = 0`).

### `EVT` (`op[7:5]`, `idx[2:0]`) & `CRC` (`op[7:5]`, `idx[2:0]`)

| Code | `EVT op` | `CRC op` |
| :---: | :--- | :--- |
| `000` | `SET` `EVENT[idx]` | `INIT` (load `crc_seed`) |
| `001` | `CLR` `EVENT[idx]` | `EN` (enable inline CRC) |
| `010` | `TOGGLE` `EVENT[idx]` | `DIS` (disable inline CRC) |
| `011` | `PULSE` (1 tick) | `FEED` (1 bit: `p_in[idx[1:0]]`, or `OSR[0]` if `idx[2]=1`) |
| `100` | Reserved | `PUSH_BYTE` (`idx[0]`=LO/HI) |
| `101` | Reserved | `LOAD_OSR` (`idx[0]`=LO/HI) |
| `110–111` | Reserved | Reserved |

---

## 3. Behavioral & Edge-Case Rules

* **Instruction timing:** Non-stalling ops with `dly` take `1 + dly` ticks. Serial ops (`p_out_ser`, `p_in_ser`, `OUT CRC`) take `(cnt + 1) + dly` ticks. `JMP`, `LDI`, and `ALU` take `1` tick. For stalling `WAIT` or blocking `PUSH`/`PULL`, `side` asserts on tick 1 and holds throughout; `dly` runs after the stall clears (`stall_ticks + 1 + dly`).
* **`OSR` counter (`0..8`, bits remaining):** `rst_n`/`core_rst` or `MOV OSR, ZERO` sets `0`. `PULL`, `LDI OSR`, and `MOV OSR, <non-ZERO>` set `8`. `OUT` saturates at `0` and shifts in zeros.
* **`ISR` counter (`0..8`, bits filled):** `rst_n`/`core_rst`, `MOV ISR, ZERO`, or a completed `PUSH` (including non-blocking drop on full FIFO) sets `0`. `MOV ISR, <non-ZERO>` sets `8`. `IN` saturates at `8`, discards oldest bits, and sets sticky `isr_ovf` in `RD_STATUS`.
* **Parallel `OUT`/`IN` pin mapping:** Bits `k = 0..3` map to `(pin[1:0] + k) mod 4`. When `cnt + 1 > 4`, extra bits on `OUT` are shifted out and dropped; on `IN`, bits `4..cnt` shift in `0`s (assembler warns).
* **4-bit `p_out`/`p_oe` in 8-bit ops:** Writes take `[3:0]`; reads zero-extend to 8 bits. (`MOV p_out, OSR` with `bitrev` reverses all 8 bits first, then writes `[3:0]`—i.e., `OSR[7:4]` reversed.)
* **`OUT X` / `OUT Y` bit placement:** Shifted-out bits land in the LSBs, zero-extended to 8 bits (e.g., `OUT Y, 1` writes `{7'b0, bit}`).
* **Strict CRC gating:** `crc_en == 1` clocks the LFSR only on active shift ticks of `OUT p_out_ser` and `IN p_in_ser` (never during `dly`, stalls, or parallel pin ops). `OUT dst=CRC` and `CRC FEED` always clock once per bit. Bits `[15:crc_width]` are masked to `0`, so `CRC_HI` returns `8'h00` when `crc_width ≤ 8`. `crc_dir` is independent of `cfg_out_shift_dir`/`cfg_in_shift_dir` (USB/1-Wire: both `1` LSB-first; CAN/CCITT: both `0` MSB-first).
* **`CLKDIV = 0`:** Clamped to `1`.
* **Simultaneous `EVENT[k]` writes:** Applied in ascending core order (`Core 0 → 1 → 2 → 3`; higher index wins).
* **Side-set override:** When `cfg_sideset_en == 1`, `side-set` overrides `OUT`, `SET`, and `MOV` writes to `p_out[cfg_sideset_pin]` in the same tick. Instructions without `side`/`dly` (`JMP`, `LDI`, `ALU`) hold the last `side` value.
* **Crossbar output rule on `uo_out[7:3]`:** Each dedicated output drives `p_out` only when **`drive_en && run_en[owner_core] && core_p_oe`**; otherwise it drives **`idle_val`** (resets to `0`; set to `1` for UART TX, SPI `CS_N`, etc., to avoid startup glitches). `uio[7:0]` go Hi-Z when `!(drive_en && run_en[owner_core] && core_p_oe)`.
* **Host IMEM gating:** Both `WR_IMEM` and `RD_IMEM` require **`run_en[i] == 0`** (single-port SRAM).
* **Hard stop, `HALT`, and `core_rst`:**
  * Host `run_en[i] = 0`: Stops immediately on next `clk`, leaves `halted[i]` unchanged, preserves `PC` and all registers, and gates `phys_oe` to `0` (`uio` Hi-Z, `uo_out` = `idle_val`).
  * `HALT` at address `k`: Sets `halted[i] <= 1`, `run_en[i] <= 0`, and leaves `PC = (k + 1) mod 256`.
  * Any `run_en[i]` `0 → 1` transition clears `halted[i]` and runs a 1-cycle start-up fetch of `IMEM[PC]` (so resuming after `HALT` runs `IMEM[k + 1]`, even if `WR_IMEM` ran while stopped).
  * `core_rst[i] = 1` (pulse): Clears `X`, `Y`, `OSR`/`osr_cnt`, `ISR`/`isr_cnt`/`isr_ovf`, FIFOs, CRC (`crc_state`/`crc_en`), `side`, `p_out`, `p_oe`, `halted[i]`, and loads `PC <= cfg_start_pc[i]`.

---

## Register Map

### Global (`WR_CFG` / `RD_CFG`, 1 byte per address)

| Address | Name | Access | Description |
| :--- | :--- | :---: | :--- |
| `0x00` | `run_en[3:0]` | R/W | `0` stops core and gates `phys_oe`; writing `1` clears `halted[i]` |
| `0x01` | `core_rst[3:0]` | W1P | Clears core state and loads `PC <= cfg_start_pc` (reads `0x00`) |
| `0x02` | `sync_bypass_lo[7:0]` | R/W | Per-pin bypass for `uio_in[7:0]` |
| `0x03` | `sync_bypass_hi[3:0]` | R/W | Per-pin bypass for `ui_in[7:4]` |
| `0x10–0x17` | `uio_owner[0..7]` | R/W | `{drive_en[7], idle_val[6], 2'b00, owner_core[1:0], core_pin[1:0]}` |
| `0x18–0x1C` | `uo_owner[3..7]` | R/W | Same format (`p_out` only if `drive_en && run_en && p_oe`, else `idle_val`) |
| `0x20–0x2F` | `in_mux` | R/W | `0x20 + 4*core + logical_pin`; selects `0..11` (`0..7`=`uio_in`, `8..11`=`ui_in[4..7]`) |

### Per-Core (`base = 0x30 + 0x10 * core_id`, `0x30–0x6F`)

| Offset | Name | Default | Description |
| :--- | :--- | :---: | :--- |
| `+0x0 / +0x1` | `cfg_clkdiv_lo / hi` | `0x0001` | Tick divider (`0` is clamped to `1`) |
| `+0x2` | `cfg_start_pc[7:0]` | `0x00` | Initial `PC` loaded by `core_rst` |
| `+0x3` | `cfg_ctrl[7:0]` | `0x00` | `[7]`=`sideset_en`, `[6:5]`=`sideset_pin`, `[4]`=`out_shift_dir`, `[3]`=`in_shift_dir`, `[2:1]`=`jmp_pin`, `[0]`=`crc_dir` |
| `+0x4` | `cfg_evt_crcw[7:0]` | `0x00` | `[7:5]`=`jmp_evt[2:0]`, `[4:0]`=`crc_width[4:0]` |
| `+0x5 / +0x6` | `cfg_crc_poly_lo / hi` | `0x0000` | 16-bit CRC polynomial |
| `+0x7 / +0x8` | `cfg_crc_seed_lo / hi` | `0x0000` | 16-bit CRC initial value loaded by `CRC INIT` |

### `RD_STATUS` Stream (auto-increment bytes)

| Offset | Contents |
| :--- | :--- |
| `0x00` | `EVENT[7:0]` |
| `0x01` | `{halted[3:0], run_en[3:0]}` |
| `0x02 + 2*i` | Core `i` flags `{tx_full, tx_empty, rx_full, rx_empty, isr_ovf, halted, run_en, 1'b0}` |
| `0x03 + 2*i` | Core `i` `PC[7:0]` |
