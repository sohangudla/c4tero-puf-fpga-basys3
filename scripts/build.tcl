#==============================================================================
# Script: build.tcl
# Description: Automated Vivado Build Flow for C4TERO PUF on Basys-3
# Target: Xilinx Artix-7 XC7A35T-1CPG236C
#==============================================================================

set rtl_files [glob -nocomplain "rtl/*.v"]
set xdc_file  "constrs/basys3_master.xdc"
set anchor_tcl "constrs/anchor_cells.tcl"
set pnr_tcl   "constrs/c4tero_p&r.tcl"
set delay_tcl "scripts/measure_loop_delays.tcl"
set rpt_dir   "reports"

puts "========================================================================"
puts ">> STARTING C4TERO PUF AUTOMATED VIVADO BUILD FLOW"
puts "========================================================================"
puts ">> Target Part: xc7a35tcpg236-1 (Digilent Basys-3)"

# Step 1: Read Design Sources
puts ">> Step 1: Reading RTL sources..."
foreach f $rtl_files {
    puts "   Reading $f"
    read_verilog $f
}

# Step 2: Read Constraints
puts ">> Step 2: Reading physical constraints..."
read_xdc $xdc_file

# Step 3: Synthesis
puts ">> Step 3: Synthesizing design (-flatten_hierarchy none)..."
synth_design -top c4tero_puf_top -part xc7a35tcpg236-1 -flatten_hierarchy none

# Step 4: Logic Optimization
puts ">> Step 4: Running logic optimization (opt_design)..."
opt_design

# Step 5: Placement & Anchor Pinning
puts ">> Step 5: Placing cell anchors..."
if {[file exists $anchor_tcl]} {
    source $anchor_tcl
}
place_design

# Step 6: 5-Stage Deterministic Routing
puts ">> Step 6: Sourcing 5-stage deterministic routing sequence..."
source $pnr_tcl

# Save post-route design checkpoint for inspection
write_checkpoint -force "$rpt_dir/post_route.dcp"

# Step 7: Measure Net Delays
puts ">> Step 7: Measuring L1 vs L2 loop delays..."
if {[file exists $delay_tcl]} {
    source $delay_tcl
}

# Step 8: Reports Generation
puts ">> Step 8: Generating Utilization and Timing Reports..."
report_utilization -file "$rpt_dir/utilization.rpt"
report_utilization -cells [get_cells -hierarchical *CC_*_inst*] -file "$rpt_dir/carry4_utilization.rpt"
report_timing_summary -file "$rpt_dir/timing_summary.rpt"
report_power -file "$rpt_dir/power.rpt"

# Step 9: Bitstream Generation
puts ">> Step 9: Writing bitstream..."
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
write_bitstream -force "c4tero_puf_top.bit"

puts "========================================================================"
puts ">> BUILD COMPLETED SUCCESSFULLY!"
puts ">> Bitstream generated: c4tero_puf_top.bit"
puts "========================================================================"
