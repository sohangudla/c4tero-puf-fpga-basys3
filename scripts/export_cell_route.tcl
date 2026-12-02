# Exports the slices of one cell and the tiles its loop / en nets pass through,
# so sw/plot_cell_route.py can draw the routing without the GUI.
# Usage: vivado -mode batch -nojournal -nolog -source scripts/export_cell_route.tcl -tclargs build/post_route.dcp reports/cell5_route.csv 5
lassign $argv dcp out cell
open_checkpoint $dcp
set c "u_array/gen_cells\[$cell\].u_cell"
set fp [open $out w]
puts $fp "kind,name,x,y"
foreach b {CC_up0 CC_up1 CC_down0 CC_down1} {
    set t [get_tiles -of_objects [get_sites -of_objects [get_cells $c/${b}_inst]]]
    puts $fp "block,$b,[get_property GRID_POINT_X $t],[get_property GRID_POINT_Y $t]"
}
foreach {name pin} [list L1 $c/CC_up1_inst/CO\[3\] L2 $c/CC_down1_inst/CO\[3\] \
                         en_up $c/lut0_up_inst/I0 en_down $c/lut0_down_inst/I0] {
    set net [get_nets -of_objects [get_pins $pin]]
    foreach t [get_tiles -of_objects [get_nodes -of_objects $net]] {
        puts $fp "net,$name,[get_property GRID_POINT_X $t],[get_property GRID_POINT_Y $t]"
    }
}
close $fp
puts ">> cell route written: $out"
