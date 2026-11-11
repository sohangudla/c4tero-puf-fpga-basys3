#==============================================================================
# File: c4tero_p&r.tcl
# Description: Automated 5-Stage Balanced Routing Script for C4TERO Cells
# Reference: "C4TERO PUF", IEEE TCSI 2025 (Section III-A, Fig. 4)
# Target: Vivado 2018.2 / Artix-7 XC7A35T (Basys-3)
#==============================================================================

puts "------------------------------------------------------------------------"
puts ">> Starting C4TERO Deterministic 5-Stage Routing Flow"
puts "------------------------------------------------------------------------"

# Ensure all unrouted nets start clean
set all_puf_nets [get_nets -hierarchical *loop_L1*]
append all_puf_nets " " [get_nets -hierarchical *loop_L2*]

# Stage 1: Route O0 -> LUT nets
puts ">> Stage 1: Routing O0 -> LUT interconnection nets..."
set o0_nets [get_nets -hierarchical -filter {NAME =~ *o_up0* || NAME =~ *o_down0*}]
if {[llength $o0_nets] > 0} {
    route_design -nets $o0_nets
}

# Stage 2: Route O2 -> MX3 nets
puts ">> Stage 2: Routing O2 -> MX3 interconnection nets..."
set o2_nets [get_nets -hierarchical -filter {NAME =~ *o_up0[2]* || NAME =~ *o_down0[2]* || NAME =~ *o_up1[2]* || NAME =~ *o_down1[2]*}]
if {[llength $o2_nets] > 0} {
    route_design -nets $o2_nets
}

# Stage 3: Route crossed loop nets L1 and L2
puts ">> Stage 3: Routing crossed feedback loops L1 and L2..."
set loop_nets [get_nets -hierarchical -filter {NAME =~ *loop_L1* || NAME =~ *loop_L2*}]
if {[llength $loop_nets] > 0} {
    route_design -nets $loop_nets
}

# Stage 4: Route en enable nets
puts ">> Stage 4: Routing enable (en) nets..."
set en_nets [get_nets -hierarchical -filter {NAME =~ *puf_en* || NAME =~ *cell_en*}]
if {[llength $en_nets] > 0} {
    route_design -nets $en_nets
}

# Stage 5: Route remaining design preserving deterministic paths
puts ">> Stage 5: Routing all remaining nets with -preserve..."
route_design -preserve

puts "------------------------------------------------------------------------"
puts ">> C4TERO Deterministic Routing Completed Successfully!"
puts "------------------------------------------------------------------------"
