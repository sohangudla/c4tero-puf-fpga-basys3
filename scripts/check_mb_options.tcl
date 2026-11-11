create_project -in_memory -part xc7a35tcpg236-1
create_bd_design test
create_bd_cell -type ip -vlnv xilinx.com:ip:microblaze:10.0 microblaze_0
puts [get_property CONFIG.OPTIONS [get_bd_automation_rules -of [get_bd_cells microblaze_0]]]
puts "DEFAULT CONFIG:"
puts [get_property DEFAULT_CONFIG [get_bd_automation_rules -of [get_bd_cells microblaze_0]]]
exit
