# Script to create a complete Vivado GUI Project (.xpr) with relative paths
set proj_name "c4tero_puf_gui"

puts ">> Creating Vivado Project: $proj_name.xpr ..."
create_project -force $proj_name ./$proj_name -part xc7a35tcpg236-1

# Add RTL sources
add_files -norecurse [glob rtl/*.v]

# Add Constraints
add_files -fileset constrs_1 -norecurse constrs/basys3_master.xdc

# Set Top
set_property top c4tero_puf_top [current_fileset]
update_compile_order -fileset sources_1

puts ">> Vivado GUI Project created successfully at: ./$proj_name/$proj_name.xpr"
exit
