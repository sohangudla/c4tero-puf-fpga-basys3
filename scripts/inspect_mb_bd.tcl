open_project mb_soc_proj/mb_soc_proj.xpr
open_bd_design mb_soc_proj/mb_soc_proj.srcs/sources_1/bd/c4tero_mb_soc/c4tero_mb_soc.bd
puts "BD CELLS:"
puts [get_bd_cells]
puts "CLK PINS:"
puts [get_bd_pins -filter {TYPE == clk}]
puts "BD PORTS:"
puts [get_bd_ports]
exit
