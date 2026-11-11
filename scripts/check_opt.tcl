set rtl_files [glob -nocomplain "rtl/*.v"]
foreach f $rtl_files { read_verilog $f }
read_xdc constrs/basys3_master.xdc
synth_design -top c4tero_puf_top -part xc7a35tcpg236-1 -flatten_hierarchy none
opt_design
report_utilization -hierarchical -file reports/opt_hierarchical.rpt
