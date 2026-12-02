#==============================================================================
# measure_loop_delays.tcl - post-route net delays of every C4TERO cell
# Reference: IEEE TCSI 72(2), 2025, Fig. 4b (slow-corner STA net delays:
#            O0->LUT 814 ps, O2->MX3 582 ps, L1 638 ps, L2 639 ps on XC7A100T).
# For each cell and branch it reports the routed delay (slow corner, max) of:
#   O0->LUT (CC0 and CC1), O2->MX3 (CC0 and CC1), the loop net, the en net.
# Output: reports/loop_delays.csv and a summary in reports/loop_delays.rpt
# Usage: source after routing (scripts/build.tcl does this).
#==============================================================================

if {![info exists c4tero_delay_tag]} { set c4tero_delay_tag "" }

# routed net delay (ps) from the net's driver to one load pin, slow corner max
proc c4tero_ndelay {drv_pin load_pin} {
    set net [get_nets -of_objects [get_pins $drv_pin]]
    set d   [get_net_delays -of_objects $net -to [get_pins $load_pin]]
    if {[llength $d] == 0} { return -1 }
    return [get_property SLOW_MAX [lindex $d 0]]
}

# clock arrival (ps) at a FF, slow corner (endpoint clock delay of its D pin)
proc c4tero_clk_arrival {ff} {
    set p [get_timing_paths -to [get_pins $ff/D] -max_paths 1 -setup]
    if {[llength $p] == 0} { return 0 }
    return [expr {round([get_property ENDPOINT_CLOCK_DELAY $p] * 1000)}]
}

# LUT input-to-output delay (ps, slow max) of the en pass LUT: the pin
# choice changes this, not the net delay
proc c4tero_lut_delay {lut} {
    set arc [get_timing_arcs -from [get_pins $lut/I0] -to [get_pins $lut/O]]
    if {[llength $arc] == 0} { return 0 }
    set d 0
    foreach p {DELAY_SLOW_MAX_RISE DELAY_SLOW_MAX_FALL} {
        if {![catch {set v [get_property $p [lindex $arc 0]]}] && $v ne "" && $v > $d} { set d $v }
    }
    return [expr {round($d * 1000)}]
}

set rows {}
set sum_skew 0.0; set max_skew 0.0; set max_en 0.0; set n 0
for {set i 0} {$i < 64} {incr i} {
    set c "u_array/gen_cells\[$i\].u_cell"
    set r [list $i]
    foreach br {up down} {
        lappend r [c4tero_ndelay $c/CC_${br}0_inst/O[0] $c/lut1_${br}_s/I3]
        lappend r [c4tero_ndelay $c/CC_${br}1_inst/O[0] $c/lut5_${br}_s/I3]
        lappend r [c4tero_ndelay $c/CC_${br}0_inst/O[2] $c/CC_${br}0_inst/DI[3]]
        lappend r [c4tero_ndelay $c/CC_${br}1_inst/O[2] $c/CC_${br}1_inst/DI[3]]
    }
    set l1  [c4tero_ndelay $c/CC_up1_inst/CO[3]   $c/CC_down0_inst/CYINIT]
    set l2  [c4tero_ndelay $c/CC_down1_inst/CO[3] $c/CC_up0_inst/CYINIT]
    # en: per-branch FF -> pass LUT net; the clock skew between the two en
    # FFs (same clock) is added to the up branch
    set enu [c4tero_ndelay $c/en_ff_up_inst/Q   $c/lut0_up_inst/I0]
    set end [c4tero_ndelay $c/en_ff_down_inst/Q $c/lut0_down_inst/I0]
    set enu [expr {$enu + [c4tero_clk_arrival $c/en_ff_up_inst] - [c4tero_clk_arrival $c/en_ff_down_inst]}]
    set enu [expr {$enu + [c4tero_lut_delay $c/lut0_up_inst]}]
    set end [expr {$end + [c4tero_lut_delay $c/lut0_down_inst]}]
    lappend r $l1 $l2 $enu $end
    # branch total of the routed segments that differ between branches
    set up_sum [expr {[lindex $r 1] + [lindex $r 2] + [lindex $r 3] + [lindex $r 4] + $l1 + $enu}]
    set dn_sum [expr {[lindex $r 5] + [lindex $r 6] + [lindex $r 7] + [lindex $r 8] + $l2 + $end}]
    set skew [expr {abs($up_sum - $dn_sum)}]
    lappend r $up_sum $dn_sum $skew
    lappend rows $r
    set sum_skew [expr {$sum_skew + $skew}]
    if {$skew > $max_skew} { set max_skew $skew }
    set ensk [expr {abs($enu - $end)}]
    if {$ensk > $max_en} { set max_en $ensk }
    incr n
}

file mkdir reports
set fp [open "reports/loop_delays${c4tero_delay_tag}.csv" w]
puts $fp "cell,up_O0_LUT_cc0,up_O0_LUT_cc1,up_O2_MX3_cc0,up_O2_MX3_cc1,down_O0_LUT_cc0,down_O0_LUT_cc1,down_O2_MX3_cc0,down_O2_MX3_cc1,L1,L2,en_up(net+lut+clk_skew),en_down(net+lut),up_total,down_total,skew"
foreach r $rows { puts $fp [join $r ","] }
close $fp

set fp [open "reports/loop_delays${c4tero_delay_tag}.rpt" w]
puts $fp "C4TERO post-route net delays (slow corner, max, ps, driver to load incl. site delay)"
puts $fp "Paper Fig. 4b (XC7A100T): O0->LUT 814, O2->MX3 582, L1 638, L2 639"
puts $fp ""
puts $fp [format "%-5s %-17s %-17s %-11s %-11s %-11s %-6s" cell "O0->LUT up/dn" "O2->MX3 up/dn" "L1" "L2" "en up/dn" skew]
foreach r $rows {
    puts $fp [format "%-5s %-17s %-17s %-11s %-11s %-11s %-6s" [lindex $r 0] \
        "[lindex $r 1]/[lindex $r 5]" "[lindex $r 3]/[lindex $r 7]" [lindex $r 9] [lindex $r 10] \
        "[lindex $r 11]/[lindex $r 12]" [format %.0f [lindex $r 15]]]
}
puts $fp ""
puts $fp [format "cells: %d   mean branch skew: %.1f ps   max branch skew: %.0f ps   max en skew: %.0f ps" \
          $n [expr {$sum_skew / $n}] $max_skew $max_en]
close $fp
puts [format ">> loop delays: mean branch skew %.1f ps, max %.0f ps, max en skew %.0f ps (reports/loop_delays${c4tero_delay_tag}.rpt)" \
      [expr {$sum_skew / $n}] $max_skew $max_en]
