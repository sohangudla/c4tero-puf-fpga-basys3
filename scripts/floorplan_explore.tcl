#==============================================================================
# floorplan_explore.tcl - implements the three floorplan variants of
# constrs/c4tero_floorplan.tcl with the paper's routing order and compares the
# per-cell branch delays. Result: reports/loop_delays_<variant>.rpt/.csv and
# reports/floorplan_comparison.txt. Then build with the best variant.
# Usage: vivado -mode batch -source scripts/floorplan_explore.tcl
#==============================================================================
file mkdir reports build
foreach f [glob rtl/*.v] { if {![string match *c4tero_puf_axi* $f]} { read_verilog $f } }
read_xdc constrs/basys3_master.xdc
synth_design -top c4tero_puf_top -part xc7a35tcpg236-1 -flatten_hierarchy rebuilt
opt_design
write_checkpoint -force build/explore_opt.dcp

set summary {}
set vlist [expr {[llength $argv] ? $argv : {mirror_far mirror_near same_clb}}]
foreach v $vlist {
    open_checkpoint build/explore_opt.dcp
    set c4tero_variant $v
    source constrs/c4tero_floorplan.tcl
    place_design
    source constrs/c4tero_route_order.tcl
    if {$v eq "mirror_far"} {
        set net [get_nets -of_objects [get_pins {u_array/gen_cells[0].u_cell/CC_up1_inst/CO[3]}]]
        report_property [lindex [get_net_delays -of_objects $net] 0]
    }
    set c4tero_delay_tag "_$v"
    source scripts/measure_loop_delays.tcl
    set fp [open reports/loop_delays_$v.rpt r]; set t [read $fp]; close $fp
    lappend summary "$v: [lindex [split [string trim $t] \n] end]"
    close_design
}
set fp [open reports/floorplan_comparison.txt a]
puts $fp "C4TERO floorplan variants (same netlist, paper routing order)"
foreach s $summary { puts $fp $s }
close $fp
foreach s $summary { puts ">> $s" }
