# ssa-iitb-winter26-i2-uart16550
# I-2: 16550-compatible UART on an AMD FPGA

**Project ID:** I-2

## Authors
Saksham Mihani, IIT Bombay

## Summary
A 16550-compatible UART with 16-byte transmit and receive FIFOs, written in Verilog for an AMD 7-series FPGA. Current status: specification written, Day-0 setup in progress, RTL and tests not started. No FPGA board is available, so board-dependent checks will be done in simulation.

## Requirements and tool versions
See `docs/Day0_Log.md`. Tools: Vivado 2026.2, Icarus Verilog, Python 3 with pySerial.

## How to reproduce the results
Not available yet.

## Results against acceptance criteria
Not available yet.

## Repository map
- `spec/I2_Specification.md`: register map, reset values, bus timing, baud divisor table, compatibility statement
- `spec/bus_timing.png`: bus timing waveform
- `docs/Day0_Log.md`: tool versions and Day-0 checks

## Licence
Code: Apache-2.0 (see `LICENSE`). Specification, report and figures: CC BY 4.0.

## Demo
Not available yet.

## AI-use disclosure
I used an AI assistant to explain concepts and to draft the specification, the Day-0 log template and this README. I reviewed the content and ran the commands in the Day-0 log myself.
