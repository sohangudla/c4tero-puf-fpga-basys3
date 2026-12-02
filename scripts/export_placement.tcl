# Writes the slice of every CARRY4 of every C4TERO cell to a CSV, so the
# placement can be drawn without the GUI (sw/plot_placement.py).
# Usage: vivado -mode batch -nojournal -nolog -source scripts/export_placement.tcl -tclargs build/post_route.dcp reports/placement.csv
lassign $argv dcp out
open_checkpoint $dcp
set fp [open $out w]
puts $fp "cell,block,x,y"
for {set i 0} {$i < 64} {incr i} {
    foreach b {CC_up0 CC_up1 CC_down0 CC_down1} {
        set loc [get_property LOC [get_cells "u_array/gen_cells\[$i\].u_cell/${b}_inst"]]
        regexp {SLICE_X(\d+)Y(\d+)} $loc -> x y
        puts $fp "$i,$b,$x,$y"
    }
}
close $fp
puts ">> placement written: $out"
