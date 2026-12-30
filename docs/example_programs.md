# Example Programs

Tick-counted listings for the 16-bit ISA in [architecture.md](architecture.md).

**Notes:**
* `PULL` and `PUSH` default to `blk = 1` (written explicitly as `block`).
* `1 tick` = `CLKDIV` cycles of `clk`.
* `sync_bypass[11:0]` is per physical input pin (`0` = 2-FF sync / `2 clk` latency; `1` = direct + ~10 ns pad delay).
* Set `p_out` to the idle level before enabling `p_oe`.

---

## 1. UART 8N1 TX (9 instructions)

* **Clock:** `50 MHz`, `CLKDIV = 54` (`115,741` baud, `8` ticks/bit)
* **Pins:** `p[0] = TX`
* **Config:** `cfg_out_shift_dir = 1` (LSB-first), `cfg_sideset_en = 0`

```text
    SET p_out_bit, 0, 1              ; 1. idle high
    SET p_oe_bit,  0, 1              ; 2. enable TX
loop:
    PULL block                       ; 3. get byte
    SET p_out_bit, 0, 0  [6]         ; 4. start bit
    SET X, 7                         ; 5. 8 data bits
bitloop:
    OUT p_out_ser, 1, 0  [6]         ; 6. send bit
    JMP X--, bitloop                 ; 7. next bit
    SET p_out_bit, 0, 1  [5]         ; 8. stop bit
    JMP loop                         ; 9. next byte
```

---

## 2. UART 8N1 RX (7 instructions)

* **Clock:** `50 MHz`, `CLKDIV = 54` (`115,741` baud, `8` ticks/bit)
* **Pins:** `p[0] = RX`
* **Config:** `cfg_in_shift_dir = 1` (LSB-first), `cfg_sideset_en = 0` *(line must idle high before first byte)*

```text
start:
    WAIT PIN, 0, low     [7]         ; 1. wait start bit
    SET X, 7             [3]         ; 2. D0 center
bitloop:
    IN  p_in_ser, 1, 0   [6]         ; 3. sample bit
    JMP X--, bitloop                 ; 4. next bit
    PUSH block                       ; 5. push byte
    WAIT PIN, 0, high                ; 6. stop high
    JMP start                        ; 7. next byte
```

---

## 3. SPI Mode 0 Controller (bit loop)

* **Clock:** `50 MHz` (`CLKDIV ≥ 2` needs no extra hold tick)
* **Pins:** `p[0] = MOSI`, `p[1] = MISO`, `p[2] = SCLK` (`side-set`), `p[3] = CS_N` (`SET p_out_bit`)
* **Config:** `cfg_sideset_en = 1`, `cfg_sideset_pin = 2`
* **Rules:** Leave ≥ 2 ticks between `CS_N` low and the first `IN`. At `CLKDIV = 1` with `sync_bypass = 0`, add `DELAY [1] side 1` before `IN`. End with `side 0` so `SCLK` returns low before raising `CS_N`.

```text
; Precondition: CS_N low >= 2 ticks earlier, byte in OSR, X = 7
bitloop:
    OUT  p_out_ser, 1, 0  side 0 [1] ; SCLK=0, MOSI out
    IN   p_in_ser,  1, 1  side 1     ; SCLK=1, MISO in
    JMP  X--, bitloop                ; next bit
    PUSH block            side 0     ; SCLK=0, push RX
```

---

## 4. $\text{I}^2\text{C}$ Controller: Write Byte + ACK + Stop (24 instructions)

* **Clock:** `50 MHz`, `CLKDIV = 100` (`2 µs`/tick; 7-tick loop = `14 µs`, `~71.4 kHz`)
* **Pins:** `p[0] = SDA`, `p[1] = SCL` *(external pull-ups required)*
* **Config:** `cfg_out_shift_dir = 0`, `cfg_in_shift_dir = 0` *(left-shift puts ACK in `ISR[0]`)*, `cfg_sideset_en = 0`

```text
start:
    SET p_out_mask, 0b0000           ; 1.  latch = 0
    SET p_oe_mask,  0b0000           ; 2.  release lines
    SET p_oe_bit,   0, 1  [1]        ; 3.  START (4 µs)
    SET p_oe_bit,   1, 1             ; 4.  SCL low
    PULL block                       ; 5.  get TX byte
    MOV OSR, ~OSR                    ; 6.  open-drain invert
    SET X, 7                         ; 7.  8 bits
tx_bit:
    OUT p_oe,       1, 0             ; 8.  drive SDA
    SET p_oe_bit,   1, 0             ; 9.  release SCL
    WAIT PIN,       1, high [2]      ; 10. stretch + 6 µs
    SET p_oe_bit,   1, 1             ; 11. SCL low
    JMP X--, tx_bit                  ; 12. next bit
    SET p_oe_bit,   0, 0             ; 13. release SDA
    SET p_oe_bit,   1, 0             ; 14. release SCL
    WAIT PIN,       1, high [2]      ; 15. stretch + 6 µs
    IN  p_in_ser,   1, 0             ; 16. sample ACK
    SET p_oe_bit,   1, 1             ; 17. SCL low
    PUSH block                       ; 18. push ACK/NACK
    SET p_oe_bit,   0, 1             ; 19. SDA low
    SET p_oe_bit,   1, 0             ; 20. release SCL
    WAIT PIN,       1, high [1]      ; 21. STOP setup (4 µs)
    SET p_oe_bit,   0, 0             ; 22. release SDA
    HALT                             ; 23. pause
    JMP start                        ; 24. restart addr 0
```

---

## 5. 10BASE-T Ethernet Manchester TX (25 instructions, stretch)

* **Clock:** `60 MHz`, `CLKDIV = 1` (`16.67 ns`/tick; `3` ticks = `50 ns` half-bit, `6` ticks = `100 ns` bit)
* **Pins:** `p[0] = TX`, `p[1] = TX_EN` *(keep `p_oe[3:2] = 00`; external differential driver/magnetics reads `TX` and `TX_EN`)*
* **Config:** `cfg_out_shift_dir = 1` (LSB-first), `cfg_sideset_en = 1`, `cfg_sideset_pin = 1` *(side-set overrides `MOV` on `p[1]`)*
* **Framing:** Host computes CRC-32 FCS, **preloads ≥ 2 bytes before setting `run_en = 1`**, and streams `[7× 0x55] + [0xD5] + [payload] + [4B FCS]` (≥ 2 bytes total).

```text
    SET   p_out_mask, 0b0000  side 0     ; 1.  TX=0, TX_EN=0
    SET   p_oe_mask,  0b0011  side 0     ; 2.  enable p[1:0]
loop:
    PULL  block               side 0     ; 3.  byte 0 (preload >= 2B)
    OUT   Y, 1                side 1     ; 4.  bit 0 -> Y, TX_EN=1
tx_loop:
    MOV   p_out, ~Y           side 1     ; 5.  1st half (~b)
    PULL  if_empty noblk      side 1 [1] ; 6.  refill OSR
    MOV   p_out, Y            side 1     ; 7.  2nd half (b)
    OUT   Y, 1                side 1     ; 8.  next bit
    JMP   TX_NEMPTY, tx_loop             ; 9.  more bytes? (holds side 1)
tx_tail:
    MOV   p_out, ~Y           side 1     ; 10. last bit 0, 1st
    SET   X, 7                side 1     ; 11. 7 bits left
    DELAY                     side 1 [0] ; 12. hold
    MOV   p_out, Y            side 1     ; 13. 2nd half
    OUT   Y, 1                side 1     ; 14. bit 1 -> Y
    JMP   X--, tx_tail_loop              ; 15. bits 1..7 (holds side 1)
tx_tail_loop:
    MOV   p_out, ~Y           side 1     ; 16. 1st half (~b)
    DELAY                     side 1 [1] ; 17. hold
    MOV   p_out, Y            side 1     ; 18. 2nd half (b)
    OUT   Y, 1                side 1     ; 19. next bit
    JMP   X--, tx_tail_loop              ; 20. loop 1..7 (holds side 1)
    SET   p_out_bit, 0, 1     side 1 [7] ; 21. TP_IDL high (133.3 ns)
    DELAY                     side 1 [7] ; 22. hold (266.7 ns total)
    SET   p_out_bit, 0, 0     side 0     ; 23. TX=0, TX_EN=0 (0V/0V)
    HALT                      side 0     ; 24. await preload
    JMP   loop                           ; 25. next frame
```

### Known Limitations on 10BASE-T
* **RX clock drift:** `WAIT PIN` currently supports `rising` or `falling` only (no "any-edge" mode), so RX uses fixed-grid `6-tick` sampling after preamble lock—works for short frames (~64–256 B), but full 1,518-byte frames across ±100 ppm oscillators can drift without mid-frame edge resync.
* **No hardware CRC-32:** Per-core CRC is 16-bit; host RP2350 handles FCS.
* **NLP link pulses:** If connected to a real Ethernet switch, RP2350 must periodically emit 16 ms Normal Link Pulses while idle.
