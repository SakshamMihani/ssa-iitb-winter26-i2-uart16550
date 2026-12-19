#!/bin/bash
# Runs every testbench with Icarus Verilog (optional: Vivado can run the same files).
mkdir -p sim_logs build
{
iverilog -g2012 -o build/baud rtl/baud_gen.v tb/tb_baud_gen.v && vvp build/baud
iverilog -g2012 -o build/tx rtl/baud_gen.v rtl/uart_tx.v tb/tb_tx.v && vvp build/tx
iverilog -g2012 -o build/loop rtl/baud_gen.v rtl/uart_tx.v rtl/uart_rx.v tb/tb_loopback.v && vvp build/loop
iverilog -g2012 -o build/fifo rtl/uart_fifo.v tb/tb_fifo.v && vvp build/fifo
} 2>&1 | grep -v '\$finish' | tee sim_logs/steps_4_7.log
iverilog -g2012 -o build/top rtl/baud_gen.v rtl/uart_tx.v rtl/uart_rx.v rtl/uart_fifo.v rtl/uart_regs.v rtl/uart_top.v tb/tb_uart_t01_t10.v \
  && vvp build/top 2>&1 | grep -v '\$finish' | tee sim_logs/T01_T10.log
rm -rf build
