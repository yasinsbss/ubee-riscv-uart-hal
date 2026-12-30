# Source run_smoke.tcl or run_full.tcl from the Vivado Tcl Console.
# Creates a separate behavioral simulation project. Does not edit HW1 sources.
set hw2_root [file normalize [file join [file dirname [info script]] ..]]
if {![info exists hw2_mode] || $hw2_mode ni {smoke full}} { error "Choose smoke or full" }
set hw2_part xc7a100tcsg324-1
set hw2_project [file join $hw2_root vivado_hw2 hw2_uart_hal.xpr]
file mkdir [file join $hw2_root evidence]
set hw2_status [file join $hw2_root evidence ${hw2_mode}_status.txt]
if {[file exists $hw2_status]} { file delete $hw2_status }
set hw2_current [current_project -quiet]
if {$hw2_current ne ""} {
  set hw2_part [get_property PART $hw2_current]
  # add_wave marks the wave layout modified; -force permits a later test launch.
  # Closing an absent simulation is harmless, so that case is intentionally caught.
  catch {close_sim -force}
  if {[file normalize [get_property DIRECTORY $hw2_current]] ne [file normalize [file join $hw2_root vivado_hw2]]} {
    close_project
  }
}
if {[current_project -quiet] eq ""} {
  if {[file exists $hw2_project]} {
    open_project $hw2_project
  } else {
    create_project hw2_uart_hal [file dirname $hw2_project] -part $hw2_part
    set_property target_language Verilog [current_project]
    add_files -norecurse [glob [file join $hw2_root IP uBee_soc src *.sv]]
    set_property include_dirs [list [file join $hw2_root IP uBee_soc src]] [get_filesets sources_1]
    create_ip -name axi_uartlite -vendor xilinx.com -library ip -version 2.0 -module_name hw2_uartlite
    set_property -dict [list CONFIG.C_BAUDRATE {9600} CONFIG.C_DATA_BITS {8} CONFIG.C_USE_PARITY {0} CONFIG.C_S_AXI_ACLK_FREQ_HZ {100000000}] [get_ips hw2_uartlite]
    generate_target all [get_ips hw2_uartlite]
    export_ip_user_files -of_objects [get_ips hw2_uartlite] -no_script -force
    add_files -fileset sim_1 -norecurse [file join $hw2_root RTL_files sim_1 tb_hw2_uart_hal.sv]
    set_property top tb_hw2_uart_hal [get_filesets sim_1]
  }
}
set hw2_header [file join $hw2_root RTL_files sim_1 hw2_paths.svh]
set hw2_f [open $hw2_header w]
puts $hw2_f "`define HW2_SMOKE [expr {$hw2_mode eq {smoke} ? 1 : 0}]"
foreach {hw2_macro hw2_value} [list HW2_IMEM [file join $hw2_root compiled_assembly_files imem_${hw2_mode}.hex] HW2_DMEM [file join $hw2_root compiled_assembly_files dmem_${hw2_mode}.hex] HW2_CSV [file join $hw2_root evidence ${hw2_mode}_results.csv] HW2_STATUS $hw2_status] {
  puts $hw2_f "`define $hw2_macro \"[string map {\\ /} $hw2_value]\""
}
close $hw2_f
set_property include_dirs [list [file join $hw2_root IP uBee_soc src] [file join $hw2_root RTL_files sim_1]] [get_filesets sim_1]
set_property top tb_hw2_uart_hal [get_filesets sim_1]
set_property xsim.simulate.runtime {0ns} [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
catch {reset_simulation}
launch_simulation
add_wave /tb_hw2_uart_hal/clk /tb_hw2_uart_hal/rst_n /tb_hw2_uart_hal/uart_tx /tb_hw2_uart_hal/uart_rx /tb_hw2_uart_hal/pc /tb_hw2_uart_hal/mcause
run all
if {[file exists $hw2_status]} {
  set hw2_f [open $hw2_status r]
  puts "HW2_RESULT $hw2_mode: [string trim [read $hw2_f]]"
  close $hw2_f
} else {
  puts "HW2_RESULT: no status file; inspect compile/simulation messages"
}
puts "Results directory: [file join $hw2_root evidence]"
