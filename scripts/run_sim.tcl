#==============================================================================
# Script: run_sim.tcl
# Description: Automated Vivado xsim Simulation Runner
#==============================================================================

set proj_dir [file normalize [pwd]]
set rtl_dir  "$proj_dir/rtl"
set sim_dir  "$proj_dir/sim"

puts ">> Compiling Verilog sources for simulation..."
exec xvlog -d SIMULATION_BEHAVIORAL "$rtl_dir/c4tero_cell.v" "$rtl_dir/c4tero_array.v" "$rtl_dir/tmv11.v" "$rtl_dir/uart_tx.v" "$rtl_dir/uart_rx.v" "$rtl_dir/puf_controller.v" "$rtl_dir/seg7_display.v" "$rtl_dir/c4tero_puf_top.v" "$sim_dir/tb_puf_top.v"

puts ">> Elaborating snapshot tb_puf_top_snap..."
exec xelab -top tb_puf_top -snapshot tb_puf_top_snap -timescale 1ns/1ps

puts ">> Running xsim..."
exec xsim tb_puf_top_snap -runall

puts ">> Simulation completed successfully!"
