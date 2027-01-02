# SPDX-FileCopyrightText: © 2026 Pozhilan Karthikeyan
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


def _ui(sel: int, cmd: int, byte_sel: int = 0) -> int:
    return ((byte_sel & 1) << 4) | ((cmd & 0x3) << 2) | (sel & 0x3)


async def set_addr(dut, addr: int) -> None:
    dut.ui_in.value = _ui(0, 0b01)
    dut.uio_in.value = addr & 0xFF
    await ClockCycles(dut.clk, 1)


async def write_word(dut, sel: int, addr: int, word: int) -> None:
    await set_addr(dut, addr)
    dut.ui_in.value = _ui(sel, 0b10)  # write low byte
    dut.uio_in.value = word & 0xFF
    await ClockCycles(dut.clk, 1)
    dut.ui_in.value = _ui(sel, 0b11)  # write high byte
    dut.uio_in.value = (word >> 8) & 0xFF
    await ClockCycles(dut.clk, 1)


async def read_word(dut, sel: int, addr: int) -> int:
    await set_addr(dut, addr)
    dut.ui_in.value = _ui(sel, 0b00, byte_sel=0)
    # 1 cycle input reg + 1 cycle SRAM read + 1 cycle margin
    await ClockCycles(dut.clk, 3)
    lo = int(dut.uo_out.value)
    dut.ui_in.value = _ui(sel, 0b00, byte_sel=1)
    await ClockCycles(dut.clk, 1)
    hi = int(dut.uo_out.value)
    return (hi << 8) | lo


@cocotb.test()
async def test_sram_stub(dut):
    """Verify all four RM_IHPSG13_1P_256x16_c2_bm_bist macros respond independently."""
    clock = Clock(dut.clk, 20, unit="ns")  # 50 MHz
    cocotb.start_soon(clock.start())

    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    # Distinct address/data pattern per macro to confirm no aliasing or cross-talk.
    patterns = [
        (0, 0x00, 0xA55A),
        (1, 0x15, 0x1234),
        (2, 0xAA, 0xBEEF),
        (3, 0xFF, 0xC33C),
    ]

    for sel, addr, word in patterns:
        await write_word(dut, sel, addr, word)

    for sel, addr, expected in patterns:
        got = await read_word(dut, sel, addr)
        assert got == expected, f"sram{sel}[0x{addr:02x}]: expected 0x{expected:04x}, got 0x{got:04x}"

    # Verify byte masking: overwrite only the high byte of sram1[0x15].
    await set_addr(dut, 0x15)
    dut.ui_in.value = _ui(1, 0b11)
    dut.uio_in.value = 0x56
    await ClockCycles(dut.clk, 1)
    got = await read_word(dut, 1, 0x15)
    assert got == 0x5634, f"sram1 byte-mask: expected 0x5634, got 0x{got:04x}"
