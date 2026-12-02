#==============================================================================
# build.tcl - complete non-project build of the Basys-3 bitstream
# Usage (from the project folder):
#   vivado -mode batch -nojournal -log reports/build.log -source scripts/build.tcl
# Steps: synthesis -> opt -> manual floorplan (constrs/c4tero_floorplan.tcl)
#        -> place -> paper routing order (constrs/c4tero_route_order.tcl)
#        -> loop-delay report -> utilization / timing / power / DRC -> bitstream
# Outputs: c4tero_puf_top.bit, build/post_route.dcp, reports/*
#==============================================================================

# "-tclargs auto" = baseline WITHOUT the manual floorplan and routing order
# (Vivado places and routes everything itself). Outputs get the suffix _auto.
set auto [expr {[lindex $argv 0] eq "auto"}]
set sfx  [expr {$auto ? "_auto" : ""}]
set part xc7a35tcpg236-1
file mkdir build reports

foreach f [lsort [glob rtl/*.v]] {
    if {[string match *c4tero_puf_axi* $f]} continue      ;# MicroBlaze wrapper is not part of this top
    read_verilog $f
}
read_xdc constrs/basys3_master.xdc

synth_design -top c4tero_puf_top -part $part -flatten_hierarchy rebuilt
report_utilization -hierarchical -file reports/utilization_hier_synth.rpt
opt_design

if {!$auto} {
    if {![info exists c4tero_variant]} { set c4tero_variant mirror_near }
    source constrs/c4tero_floorplan.tcl
}
place_design
report_utilization -file reports/utilization$sfx.rpt
report_utilization -hierarchical -file reports/utilization_hier$sfx.rpt

if {$auto} { route_design } else { source constrs/c4tero_route_order.tcl }
write_checkpoint -force build/post_route$sfx.dcp

set c4tero_delay_tag $sfx
source scripts/measure_loop_delays.tcl

report_timing_summary -max_paths 10 -file reports/timing_summary$sfx.rpt
report_power -file reports/power$sfx.rpt
report_drc -file reports/drc$sfx.rpt
report_route_status -file reports/route_status$sfx.rpt

set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
write_bitstream -force c4tero_puf_top$sfx.bit
puts ">> BUILD DONE: c4tero_puf_top$sfx.bit"
