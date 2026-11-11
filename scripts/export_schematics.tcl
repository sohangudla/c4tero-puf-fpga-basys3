# Script to generate schematics and create GUI project
set proj_dir [file normalize [pwd]]
set rtl_files [glob -nocomplain "rtl/*.v"]
set xdc_file  "constrs/basys3_master.xdc"

# Synthesize design in memory
foreach f $rtl_files { read_verilog $f }
read_xdc $xdc_file
synth_design -top c4tero_puf_top -part xc7a35tcpg236-1 -flatten_hierarchy none

# Export top-level schematic
write_schematic -format pdf -orientation landscape -force "reports/c4tero_top_schematic.pdf"

# Export single C4TERO cell schematic
show_schematic [get_cells u_array/gen_cells[0].u_cell]
write_schematic -format pdf -orientation landscape -force "reports/c4tero_cell_schematic.pdf"

puts ">> Schematics exported to reports/c4tero_top_schematic.pdf and reports/c4tero_cell_schematic.pdf"
exit
