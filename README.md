# I-2: 16550-compatible UART (SSA IITB Winter Project)

Verilog UART with the 16550 register map: baud generator, transmitter, receiver, two 16-byte FIFOs, register block.
Target: AMD FPGA (Vivado). No board used: verification is by simulation.

## Folder layout
| Folder | Contents |
|---|---|
| `rtl/` | `baud_gen.v`, `uart_tx.v`, `uart_rx.v`, `uart_fifo.v`, `uart_regs.v`, `uart_top.v` (top module = `uart_top`) |
| `tb/` | one testbench per block, plus `tb_uart_t01_t10.v` (the T01–T10 tests on the full UART) |
| `sim_logs/` | `T01_T10.log` (full-UART tests), `steps_4_7.log` (block-level tests) |

## Register map (address = 3 bits)
| Addr | DLAB | Read | Write | Reset value |
|---|---|---|---|---|
| 0 | 0 | RBR (receive data) | THR (transmit data) | 00 (RBR empty) |
| 0 | 1 | DLL | DLL | 00 |
| 1 | 0 | IER | IER (bits 3:0) | 00 |
| 1 | 1 | DLM | DLM | 00 |
| 2 | x | IIR | FCR | IIR = 01 |
| 3 | x | LCR | LCR | 00 |
| 4 | x | MCR (bits 4:0) | MCR | 00 |
| 5 | x | LSR | ignored | 60 |
| 6 | x | MSR | ignored | 00 |
| 7 | x | SCR | SCR | 00 |

Baud divisor: `divisor = f_clk / (16 × baud)`, loaded into DLM:DLL. Divisor 0 stops the baud generator.

## Bus timing
Synchronous, one clock per access. Hold `addr` (plus `wdata` and `wr_en`, or `rd_en`) through a rising clock edge.
`rdata` is combinational from `addr`. Read side effects (RBR pop, LSR/MSR/IIR clear) happen on the edge where `rd_en = 1`.

## Tests (`tb/tb_uart_t01_t10.v`)
| Test | What it checks |
|---|---|
| T01 | all registers have their reset values |
| T02 | write/read back of LCR, IER, MCR, SCR; LSR and MSR are read-only |
| T03 | DLAB switches addresses 0/1 between RBR/THR/IER and DLL/DLM; values are kept |
| T04 | initialisation: divisor, 8N1, FIFO enable, IIR shows FIFO bits |
| T05 | transmit: exact bits on the TX pin for 8N1 and 8E1 |
| T06 | receive: bytes driven on the RX pin are read from RBR in order |
| T07 | parity: good frame accepted; bad parity sets PE and the line-status interrupt |
| T08 | framing error (stop bit 0) and break (BI + FE); normal reception after break |
| T09 | 4 bytes queued together are sent back to back and received in order |
| T10 | 17 bytes without reading: FIFO keeps 16, 17th dropped, OE set and cleared by LSR read |

## How to run
Vivado: add `rtl/*.v` as design sources and `tb/*.v` as simulation sources. Set a testbench as top and run behavioral simulation.
Icarus Verilog: `bash run_all.sh`.

## Compatibility statement
Matches the 16550: register map and DLAB, 5–8 data bits, 1/1.5/2 stop bits, even/odd/stick parity, break, 16-byte FIFOs,
trigger levels 1/4/8/14, FIFO reset, line-status/receive-data/THRE/modem-status interrupts, MCR loopback, MSR.
Differences: no character-timeout interrupt; no DMA mode pins (RXRDY/TXRDY); PE/FE/BI in LSR show the byte at the head of the
RX FIFO; DLL, DLM and SCR reset to 00 (undefined in the original chip).

## Week 3 (T11–T16 and timing)
| Item | File |
|---|---|
| T11–T15 and T16 random stress (10,000 bytes) | `tb/tb_uart_t11_t16.v` |
| Constraints (100 MHz clock, I/O delays) | `constraints/uart.xdc` |
| Run everything in Vivado | `source <folder>/run_week3.tcl` |
| Logs and timing reports | `sim_logs/`, `reports/` |

RTL change: 2-flop synchronizers added on the modem inputs.

Implementation top is `uart_fpga_top`: `uart_top` with a register on every pin. At the pins, `rdata` is valid
after the 2nd rising clock edge; other outputs are delayed by one clock. Without it, the combinational
`addr` to `rdata` path took 10.9 ns and failed 100 MHz timing.
