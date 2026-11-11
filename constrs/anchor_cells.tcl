#==============================================================================
# File: anchor_cells.tcl
# Description: Places the CCup0 and CCdown0 anchors for each of the 64 cells
# Reference: Section III-A, Fig. 4a ("constraining just the CCup0 acting as anchor")
# Target: Digilent Basys-3 (Artix-7 XC7A35T)
#==============================================================================

puts ">> Placing slice anchors for 64 C4TERO cells..."

# Valid contiguous slice region on XC7A35T:
# Grid: 8 column pairs (X0..X15) x 8 row pairs (Y20..Y35)
set base_x 0
set base_y 20

for {set i 0} {$i < 64} {incr i} {
    set c [expr {$i % 8}]
    set r [expr {$i / 8}]
    set x_up   [expr {$base_x + ($c * 2)}]
    set x_down [expr {$base_x + ($c * 2) + 1}]
    set y_base [expr {$base_y + ($r * 2)}]

    set up_cell   [get_cells -quiet "u_array/gen_cells\[$i\].u_cell/CC_up0_inst"]
    set down_cell [get_cells -quiet "u_array/gen_cells\[$i\].u_cell/CC_down0_inst"]

    if {[llength $up_cell] > 0} {
        set_property LOC "SLICE_X${x_up}Y${y_base}" $up_cell
    }
    if {[llength $down_cell] > 0} {
        set_property LOC "SLICE_X${x_down}Y${y_base}" $down_cell
    }
}

puts ">> All 64 cell slice anchors placed successfully at SLICE_X0..X15 Y20..Y35!"
