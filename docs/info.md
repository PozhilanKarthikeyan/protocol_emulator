## How it works

General-purpose Protocol Emulator ASIC (Jane Street ASIC Challenge). The repository currently contains the baseline Tiny Tapeout template (`uo_out = ui_in + uio_in`); replace this summary once the RTL described in [architecture.md](architecture.md) is implemented.

## How to test

Run the cocotb testbench in `test/` using `make` (`iverilog -g2012` + `cocotb`).

## External hardware

* External pull-up resistors on `SDA` and `SCL` for $\text{I}^2\text{C}$ open-drain operation.
* External differential transceiver / magnetics front end for 10BASE-T Ethernet TX.
