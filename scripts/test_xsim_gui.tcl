open_project c4tero_puf_gui/c4tero_puf_gui.xpr
set_property top tb_c4tero_cell [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation -step compile
launch_simulation -step elaborate
puts "SIMULATION ELABORATION PASSED SUCCESSFULLY!"
exit
