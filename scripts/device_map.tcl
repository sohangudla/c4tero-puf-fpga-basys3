# Prints the CLB / INT column layout of the XC7A35T so the C4TERO floorplan
# can pick mirrored CLBLL_L | INT_L | INT_R | CLBLL_R tile groups.
# Usage: vivado -mode batch -source scripts/device_map.tcl
link_design -part xc7a35tcpg236-1
set fp [open "reports/device_map.txt" w]
foreach y {0 25 50 75 100 125 149} {
    puts $fp "=== row of SLICE_X*Y$y ==="
    foreach s [lsort -dictionary [get_sites -quiet SLICE_X*Y$y]] {
        set t [get_tiles -of_objects $s]
        puts $fp [format "%-14s %-8s %-18s %-10s COL=%s" $s [get_property SITE_TYPE $s] $t [get_property TYPE $t] [get_property COLUMN $t]]
    }
}
puts $fp "=== INT tiles in one row (to see INT_L/INT_R pairing) ==="
set row [get_property ROW [get_tiles -of_objects [get_sites SLICE_X0Y50]]]
foreach t [lsort -dictionary [get_tiles -filter "ROW == $row"]] {
    puts $fp [format "%-22s %-12s COL=%s" $t [get_property TYPE $t] [get_property COLUMN $t]]
}
puts $fp "=== clock regions ==="
foreach cr [get_clock_regions] {
    puts $fp "$cr [get_property TOP_LEFT_TILE $cr] [get_property BOTTOM_RIGHT_TILE $cr]"
}
close $fp
puts "device map written"
