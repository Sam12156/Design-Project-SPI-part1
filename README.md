# Design-Project-SPI-part1

ECE 520/L Design Project Part 1: a 16-bit SPI master in Verilog, verified in a standalone Vivado simulation project.

The master runs in SPI Mode 3 (CPOL = 1, CPHA = 1), sends and receives 16 bits at the same time (full duplex), and has a configurable SCLK:



## Modules

| File | Description |
|---|---|
| `spi_clk_div.v` | Makes one-cycle `fall_en` / `rise_en` pulses for each SCLK edge (no second clock domain) |
| `spi_shift_reg.v` | Shifts MOSI out MSB first on `fall_en`, shifts MISO in on `rise_en`, latches `rx_data` |
| `spi_cs_ctrl.v` | Drives the active-low `cs_n` (deassert wins if both requests arrive together) |
| `spi_fsm.v` | IDLE / TRANSFER / DONE sequencer: drives `sclk`, `busy`, `done` and all control pulses |
| `spi_master.v` | Top level: wires and submodule instances only, no logic |

`rx_data` is already valid in the cycle where `done` is high, because `latch_rx` fires one cycle before `done`.

## Testbenches

All testbenches check themselves and print `PASSED` or `FAILED` with an error count.

| File | What it checks |
|---|---|
| `tb_spi_clk_div.v` | Reset, pulses alternate starting with `fall_en`, (clk_div + 1)-cycle spacing, disable, clk_div = 0 |
| `tb_spi_shift_reg.v` | Reset, shift out 0xA5C3 MSB first, shift in 0xFF00, load priority over `fall_en` |
| `tb_spi_cs_ctrl.v` | Reset, assert, deassert, deassert priority |
| `tb_spi_fsm.v` | Full transfer, one-cycle pulses, start while busy is dropped, `spi_en` behavior |
| `tb_spi_master.v` | Full transfers against a simulated SPI slave: TX 0xA5C3, RX 0x1940 (light value 0xCA = 202), back-to-back transfers, `spi_en` = 0 |



## Simulation results

### tb_spi_clk_div
![tb_spi_clk_div waveform](screenshots/tb_spi_clk_div.png)

### tb_spi_shift_reg
![tb_spi_shift_reg waveform](screenshots/tb_spi_shift_reg.png)

### tb_spi_cs_ctrl
![tb_spi_cs_ctrl waveform](screenshots/tb_spi_cs_ctrl.png)

### tb_spi_fsm
![tb_spi_fsm waveform](screenshots/tb_spi_fsm.png)

### tb_spi_master
![tb_spi_master waveform](screenshots/tb_spi_master.png)

