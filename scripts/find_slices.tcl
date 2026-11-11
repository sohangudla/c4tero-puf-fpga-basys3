link_design -part xc7a35tcpg236-1
for {set x 0} {$x < 10} {incr x} {
    set s [get_sites -quiet "SLICE_X${x}Y20"]
    puts "SLICE_X${x}Y20 exists: [expr {[llength $s] > 0}]"
}
exit
