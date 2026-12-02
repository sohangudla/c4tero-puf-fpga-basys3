# Programs the Basys-3 over USB without the Vivado GUI.
# Usage: vivado -mode batch -nojournal -nolog -source scripts/program_board.tcl -tclargs c4tero_puf_top.bit
set bit [lindex $argv 0]
if {$bit eq ""} { set bit c4tero_puf_top.bit }
open_hw
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
current_hw_device $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
puts ">> programmed $bit into $dev"
close_hw_target
disconnect_hw_server
