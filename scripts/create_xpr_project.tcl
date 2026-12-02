# Recreates the Vivado GUI project c4tero_puf_gui/ from the current sources.
# Usage (from the project folder): vivado -mode batch -source scripts/create_xpr_project.tcl
# The manual floorplan and the paper's routing order run automatically as
# tcl.pre hooks of place_design and route_design.
set proj c4tero_puf_gui
create_project -force $proj ./$proj -part xc7a35tcpg236-1

foreach f [lsort [glob rtl/*.v]] {
    if {![string match *c4tero_puf_axi* $f]} { add_files -norecurse $f }
}
add_files -fileset constrs_1 -norecurse constrs/basys3_master.xdc
add_files -fileset sim_1 -norecurse [list sim/tb_puf_top.v sim/tb_c4tero_array.v sim/xadc_stim.txt]
set_property top c4tero_puf_top [current_fileset]
set_property top tb_puf_top [get_filesets sim_1]
set_property verilog_define {C4TERO_BEHAV_SIM C4TERO_TEMP_SRC=tb_puf_top.env_temp} [get_filesets sim_1]

set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY rebuilt [get_runs synth_1]
set root [file normalize [pwd]]
set fp [open $root/constrs/pre_place.tcl w]
puts $fp "cd {$root}\nset c4tero_variant mirror_near\nsource constrs/c4tero_floorplan.tcl"
close $fp
set fp [open $root/constrs/pre_route.tcl w]
puts $fp "cd {$root}\nsource constrs/c4tero_route_order.tcl"
close $fp
set_property STEPS.PLACE_DESIGN.TCL.PRE $root/constrs/pre_place.tcl [get_runs impl_1]
set_property STEPS.ROUTE_DESIGN.TCL.PRE $root/constrs/pre_route.tcl [get_runs impl_1]
update_compile_order -fileset sources_1
puts ">> created $proj/$proj.xpr"
