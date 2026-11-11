#==============================================================================
# Script: measure_loop_delays.tcl
# Description: Measures L1 and L2 net delays on routed C4TERO cells
#==============================================================================

# Auto-open design if not already open
if {[llength [get_designs -quiet]] == 0} {
    if {[file exists "c4tero_puf_top_routed.dcp"]} {
        puts ">> Loading routed checkpoint c4tero_puf_top_routed.dcp..."
        open_checkpoint "c4tero_puf_top_routed.dcp"
    } elseif {[file exists "c4tero_puf_gui/c4tero_puf_gui.runs/impl_1/c4tero_puf_top_routed.dcp"]} {
        puts ">> Loading routed checkpoint c4tero_puf_gui/c4tero_puf_gui.runs/impl_1/c4tero_puf_top_routed.dcp..."
        open_checkpoint "c4tero_puf_gui/c4tero_puf_gui.runs/impl_1/c4tero_puf_top_routed.dcp"
    } else {
        catch { open_run impl_1 }
    }
}

puts "========================================================================"
puts ">> POST-ROUTE C4TERO LOOP DELAY MATCHING REPORT (L1 vs L2)"
puts "========================================================================"
puts [format "%-10s | %-15s | %-15s | %-15s" "Cell" "L1 Delay (ps)" "L2 Delay (ps)" "Delta T (ps)"]
puts "------------------------------------------------------------------------"

set max_delta 0
set total_delta 0
set valid_count 0

for {set i 0} {$i < 64} {incr i} {
    set l1_net [get_nets -quiet "u_array/gen_cells\[$i\].u_cell/loop_L1"]
    if {[llength $l1_net] == 0} {
        set l1_net [get_nets -quiet "*gen_cells\[$i\]*loop_L1*"]
    }
    set l2_net [get_nets -quiet "u_array/gen_cells\[$i\].u_cell/loop_L2"]
    if {[llength $l2_net] == 0} {
        set l2_net [get_nets -quiet "*gen_cells\[$i\]*loop_L2*"]
    }

    if {[llength $l1_net] > 0 && [llength $l2_net] > 0} {
        # Extract net delay to feedback CYINIT pin using SLOW_MAX property
        set nd1 [get_net_delays -quiet -of_objects $l1_net -filter {TO_PIN =~ *CC_down0_inst/CYINIT*}]
        if {[llength $nd1] == 0} {
            set nd1 [get_net_delays -quiet -of_objects $l1_net]
            set nd1 [lindex $nd1 end]
        } else {
            set nd1 [lindex $nd1 0]
        }

        set nd2 [get_net_delays -quiet -of_objects $l2_net -filter {TO_PIN =~ *CC_up0_inst/CYINIT*}]
        if {[llength $nd2] == 0} {
            set nd2 [get_net_delays -quiet -of_objects $l2_net]
            set nd2 [lindex $nd2 end]
        } else {
            set nd2 [lindex $nd2 0]
        }

        set d1_ps [get_property -quiet SLOW_MAX $nd1]
        set d2_ps [get_property -quiet SLOW_MAX $nd2]

        if {$d1_ps ne "" && $d2_ps ne ""} {
            set delta [expr {abs($d1_ps - $d2_ps)}]
            if {$delta > $max_delta} { set max_delta $delta }
            set total_delta [expr {$total_delta + $delta}]
            incr valid_count
            puts [format "Cell %-5d | %-15d | %-15d | %-15d" $i $d1_ps $d2_ps $delta]
        }
    }
}

puts "------------------------------------------------------------------------"
if {$valid_count > 0} {
    set avg_delta [expr {$total_delta / double($valid_count)}]
    puts [format ">> Evaluated %d cells. Average Skew: %.2f ps, Max Skew: %d ps" $valid_count $avg_delta $max_delta]
} else {
    puts ">> Note: To extract delays, run with an open implemented design: open_run impl_1"
}
puts "========================================================================"
