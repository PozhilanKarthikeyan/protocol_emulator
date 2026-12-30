# Host Bus & Dibit Protocol

Wire-level spec for the **2-bit split toggle-strobe host bus**. For the pin budget and overall system architecture, see [architecture.md](architecture.md).

---

## 1. What Is a Dibit?

A **dibit** is a 2-bit symbol (`00`, `01`, `10`, or `11`), so 4 dibits form one 8-bit byte over `H_DIN[1:0]` and `H_DOUT[1:0]`.

---

## 2. Signals

| Signal | Pin | Driven By | Role |
| :--- | :---: | :---: | :--- |
| **`H_CS_N`** | `ui_in[3]` | Host | Frame select (active low). Raising `1` resets `dibit_cnt` and the packet FSM. |
| **`H_STB`** | `ui_in[2]` | Host | Toggle strobe. Both `0→1` and `1→0` edges transfer 1 dibit. |
| **`H_DIN[1:0]`** | `ui_in[1:0]` | Host | Incoming commands, addresses, firmware, and TX data. |
| **`H_DOUT[1:0]`** | `uo_out[1:0]` | ASIC | Outgoing firmware readback, RX data, config, and status. |
| **`ASIC_RDY`** | `uo_out[2]` | ASIC | Status and flow-control signal (table below). |

### `ASIC_RDY` States

| Bus State | `ASIC_RDY = 1` | `ASIC_RDY = 0` |
| :--- | :--- | :--- |
| Idle (`H_CS_N = 1`) | At least one RX FIFO has data (IRQ) | All RX FIFOs are empty |
| `WR_TX` (`H_CS_N = 0`) | TX FIFO has room | TX FIFO full (host pauses) |
| `RD_RX` (`H_CS_N = 0`) | RX FIFO has more bytes | RX FIFO empty (done) |

During `WR_IMEM`, `RD_IMEM`, `WR_CFG`, and `RD_CFG`, accesses finish in 1 clock cycle, so `ASIC_RDY` stays `1`.

---

## 3. Byte-to-Dibit Order (MSB-First)

![Byte-to-Dibit Slicing](dibit_slicing.png)

---

## 4. Timing Rules (50 MHz `clk`)

* **Single clock domain:** `H_CS_N`, `H_STB`, and `H_DIN[1:0]` pass through 2-FF synchronizers clocked by `clk` (`20 ns` period).
* **Data before strobe:** Update `H_DIN[1:0]` about 10–20 ns **before** flipping `H_STB` so the data settles before `stb_edge` fires.
* **Hold between flips:** Keep `H_STB` steady for at least **3–4 `clk` cycles (60–80 ns)**. Writes reach up to **33.3 Mbps**; reads reach about **25 Mbps** (half-duplex per transaction).
* **Read turnaround:** Wait **~80 ns (4–5 `clk` cycles)** after a read command/address or after flipping `H_STB` before sampling `H_DOUT[1:0]`.

---

## 5. Packet Format & Opcodes

While `H_CS_N = 0`, every packet starts with a command byte:

```text
Bit: [ 7  6  5 ] [ 4  3  2  1  0 ]
       OPCODE      LANE / REG
```

| Opcode | Command | `ADDR` Byte? | Purpose |
| :---: | :--- | :---: | :--- |
| `000` | `RD_STATUS` | No | Read global and per-core status flags and `PC` |
| `001` | `WR_IMEM` | Yes | Burst-load IMEM (`run_en == 0` only, atomic word write) |
| `010` | `RD_IMEM` | Yes | Read back IMEM (`run_en == 0` only) |
| `011` | `WR_CFG` | Yes | Write config registers ([register map](isa_reference.md#register-map)) |
| `100` | `WR_TX` | No | Stream TX FIFO bytes (backpressured by `ASIC_RDY`) |
| `101` | `RD_RX` | No | Stream RX FIFO bytes (ended when `ASIC_RDY = 0`) |
| `110` | `RD_CFG` | Yes | Read back config registers |

Data bytes stream continuously until the host raises `H_CS_N = 1`.

---

## 6. Example A: Write & Verify `16'hA35C` at `imem[0x02]`

Assumes 16-bit instructions (2 bytes/word) and Lane 0 stopped (`run_en = 0`).

**Write (`WR_IMEM`):** send `CMD = 0x20`, `ADDR = 0x02`, `DATA_HI = 0xA3`, `DATA_LO = 0x5C`.

![WR_IMEM Waveform](wr_imem_waveform.png)

`0xA3` is held in `word_hi`; `imem[0x02]` is written only when `0x5C` completes the word, and `addr` increments to `0x03`. Raising `H_CS_N = 1` mid-word aborts without writing a partial instruction.

**Read back (`RD_IMEM`):** send `CMD = 0x40` and `ADDR = 0x02`; the ASIC loads `imem[0x02]` and drives `0xA3[7:6] = 10` onto `H_DOUT[1:0]`.  
Wait ~80 ns, then repeat **sample `H_DOUT` → flip `H_STB` → wait ~80 ns** for 8 dibits (`10,10,00,11` = `0xA3`, then `01,01,11,00` = `0x5C`).  
On the 4th flip of `0xA3`, the ASIC loads `0x5C` into `tx_shift`. Raise `H_CS_N = 1` to finish.

---

## 7. Example B: TX & RX FIFO Bursts

* **Write `"Hi"` (`WR_TX`, Lane 0):**
  1. Pull `H_CS_N = 0` and send `CMD = 0x80`.
  2. Stream `'H'` (`0x48` = `01,00,10,00`) into `tx_fifo[0]`.
  3. While `ASIC_RDY == 1`, stream `'i'` (`0x69` = `01,10,10,01`). Pause if `ASIC_RDY` drops to `0`.
  4. Raise `H_CS_N = 1`.

* **Read `0xA5` (`RD_RX`, Lane 0):**
  1. When Lane 0 receives `0xA5` while idle, `ASIC_RDY` goes `1`.
  2. Pull `H_CS_N = 0` and send `CMD = 0xA0`; the ASIC drives `0xA5[7:6] = 10` on `H_DOUT[1:0]`.
  3. Wait ~80 ns, read 4 dibits (`10,10,01,01` = `0xA5`), see `ASIC_RDY = 0` (empty), and raise `H_CS_N = 1`.
