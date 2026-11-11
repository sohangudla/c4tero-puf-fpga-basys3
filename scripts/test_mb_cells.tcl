create_project -in_memory -part xc7a35tcpg236-1
create_bd_design test
create_bd_cell -type ip -vlnv xilinx.com:ip:microblaze:10.0 microblaze_0
apply_bd_automation -rule xilinx.com:bd_rule:microblaze -config { \
    local_mem "32KB" \
    ecc "None" \
    cache "None" \
    debug_module "Debug Only" \
    axi_periph "1" \
    axi_intc "0" \
    clk "New Clocking Wizard (100 MHz)" \
} [get_bd_cells /microblaze_0]

puts "==================== ALL CELLS ===================="
foreach c [get_bd_cells] {
    puts "CELL: $c ([get_property VLNV $c])"
}
exit
