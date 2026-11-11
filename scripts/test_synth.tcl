# Quick synthesis check script with proper quoting for paths with spaces
set rtl_files [glob -nocomplain "rtl/*.v"]
set xdc_file  "constrs/basys3_master.xdc"

foreach f $rtl_files {
    puts "Reading $f"
    read_verilog $f
}
read_xdc $xdc_file
synth_design -top c4tero_puf_top -part xc7a35tcpg236-1 -flatten_hierarchy none
report_utilization
