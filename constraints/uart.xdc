# 100 MHz system clock (part xc7a35tcpg236-1)
create_clock -period 10.000 -name clk [get_ports clk]

# Virtual clock for the outside device that drives and reads the pins.
# The 4 ns latency stands for the clock delay inside the FPGA (clock buffer + routing).
create_clock -period 10.000 -name vclk
set_clock_latency 4.000 [get_clocks vclk]

# Input delays on every input except the clock
set in_ports [get_ports {rst addr[*] wr_en rd_en wdata[*] sin cts_n dsr_n ri_n dcd_n}]
set_input_delay -clock vclk -max 1.000 $in_ports
set_input_delay -clock vclk -min 0.500 $in_ports

# Outputs have their own virtual clock. 2 ns lies inside the window set by the
# on-chip clock delay plus output buffer (about 2.8 ns fast corner, 9.1 ns slow corner).
create_clock -period 10.000 -name vclk_out
set_clock_latency 2.000 [get_clocks vclk_out]

# Output delays on every output
set out_ports [get_ports {rdata[*] intr sout dtr_n rts_n out1_n out2_n}]
set_output_delay -clock vclk_out -max 0.500 $out_ports
set_output_delay -clock vclk_out -min 0.000 $out_ports

set_property IOSTANDARD LVCMOS33 [get_ports *]

# Put each output register inside its pin cell (no long wire to the pin)
set_property IOB TRUE $out_ports
