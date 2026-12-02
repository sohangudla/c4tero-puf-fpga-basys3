# Tries LUT input pins A1..A5 for the up-branch en pass LUT (mirror_near floorplan)
# and writes reports/loop_delays_enpin_<pin>.rpt. Usage: vivado -mode batch -source scripts/en_pin_explore.tcl
file mkdir reports build
foreach f [glob rtl/*.v] { if {![string match *c4tero_puf_axi* $f]} { read_verilog $f } }
read_xdc constrs/basys3_master.xdc
synth_design -top c4tero_puf_top -part xc7a35tcpg236-1 -flatten_hierarchy rebuilt
opt_design
write_checkpoint -force build/enpin_opt.dcp
foreach pin {A2 A3 A4 A5} {
    open_checkpoint build/enpin_opt.dcp
    set c4tero_variant mirror_near
    set c4tero_en_pin_up $pin
    source constrs/c4tero_floorplan.tcl
    place_design
    source constrs/c4tero_route_order.tcl
    set c4tero_delay_tag "_enpin_$pin"
    source scripts/measure_loop_delays.tcl
    close_design
}
