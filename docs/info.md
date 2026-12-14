<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

Initial SystemVerilog setup for the Protocol Emulator ASIC (Jane Street ASIC Challenge). Currently implements the baseline Tiny Tapeout template (`uo_out = ui_in + uio_in`) prior to protocol emulator RTL integration.

## How to test

Run the cocotb testbench in `test/` using `make` (`iverilog -g2012` + `cocotb`).

## External hardware

List external hardware used in your project (e.g. PMOD, LED display, etc), if any
