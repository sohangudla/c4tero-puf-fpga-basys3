#==============================================================================
# c4tero_route_order.tcl - routing order of the paper (Fig. 4 caption):
#   (1) O0 -> LUT nets   (2) O2 -> MX3 nets   (3) L1 and L2 nets
#   (4) en nets          (5) remaining nets with route_design -preserve
# Nets are taken from the CARRY4 / LUT pins of every cell, so the selection
# does not depend on synthesis net names. Run after place_design.
#==============================================================================

proc c4tero_cell_nets {kind} {
    set nets {}
    for {set i 0} {$i < 64} {incr i} {
        set c "u_array/gen_cells\[$i\].u_cell"
        switch $kind {
            o0 { foreach cc {CC_up0 CC_up1 CC_down0 CC_down1} {
                     lappend nets [get_nets -of_objects [get_pins $c/${cc}_inst/O[0]]] } }
            o2 { foreach cc {CC_up0 CC_up1 CC_down0 CC_down1} {
                     lappend nets [get_nets -of_objects [get_pins $c/${cc}_inst/O[2]]] } }
            loop { lappend nets [get_nets -of_objects [get_pins $c/CC_up1_inst/CO[3]]]
                   lappend nets [get_nets -of_objects [get_pins $c/CC_down1_inst/CO[3]]] }
            en  { lappend nets [get_nets -of_objects [get_pins $c/lut0_up_inst/I0]]
                  lappend nets [get_nets -of_objects [get_pins $c/lut0_down_inst/I0]] }
        }
    }
    return [lsort -unique $nets]
}

set step 1
foreach kind {o0 o2 loop en} label {"O0 -> LUT" "O2 -> MX3" "L1 / L2 loops" "en"} {
    set n [c4tero_cell_nets $kind]
    puts ">> Routing stage $step: $label ([llength $n] nets)"
    route_design -nets $n
    incr step
}
puts ">> Routing stage 5: remaining nets (route_design -preserve)"
route_design -preserve
