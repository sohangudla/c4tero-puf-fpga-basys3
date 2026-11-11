set proj_dir [file normalize [pwd]]
set rtl_dir  "$proj_dir/rtl"
set sim_dir  "$proj_dir/sim"

exec xvlog -d SIMULATION_BEHAVIORAL "$rtl_dir/c4tero_cell.v" "$sim_dir/tb_c4tero_cell.v"
exec xelab -top tb_c4tero_cell -snapshot tb_c4tero_cell_snap -timescale 1ns/1ps
exec xsim tb_c4tero_cell_snap -runall
exit
