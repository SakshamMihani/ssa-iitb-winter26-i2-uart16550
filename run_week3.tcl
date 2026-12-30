# Runs T11-T16, then implementation and timing reports.
# In the Vivado Tcl Console:  source C:/i2/run_week3.tcl
set root [file dirname [file normalize [info script]]]
file mkdir $root/reports $root/sim_logs

create_project -force week3 $root/build -part xc7a35tcpg236-1
add_files -norecurse [glob $root/rtl/*.v]
add_files -fileset constrs_1 -norecurse $root/constraints/uart.xdc
add_files -fileset sim_1 -norecurse $root/tb/tb_uart_t11_t16.v
set_property top uart_fpga_top [current_fileset]
set_property top tb_uart_t11_t16 [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# simulation
launch_simulation
close_sim
set simdir $root/build/week3.sim/sim_1/behav/xsim
file copy -force $simdir/T11_T15.log $root/sim_logs/T11_T15.log
file copy -force $simdir/T16_random.log $root/sim_logs/T16_random.log

# synthesis + implementation
launch_runs impl_1 -jobs 4
wait_on_run impl_1
open_run impl_1
report_timing_summary -delay_type min_max -report_unconstrained -file $root/reports/timing_summary.rpt
check_timing -verbose -file $root/reports/check_timing.rpt

set wns [get_property SLACK [get_timing_paths -delay_type max]]
set whs [get_property SLACK [get_timing_paths -delay_type min]]
puts "=============================="
puts "SETUP slack (WNS) = $wns ns"
puts "HOLD  slack (WHS) = $whs ns"
puts "=============================="
