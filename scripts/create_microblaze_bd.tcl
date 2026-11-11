# Create Vivado MicroBlaze SoC Project for C4TERO PUF
# Reference: IEEE TCSI 2025 (Section IV, Figure 7)

set proj_dir "./mb_soc_proj"
create_project -force -part xc7a35tcpg236-1 mb_soc_proj $proj_dir

# Add RTL source files
add_files [list rtl/c4tero_cell.v rtl/c4tero_array.v rtl/tmv11.v rtl/c4tero_puf_axi.v]
update_compile_order -fileset sources_1

# Create Block Design
create_bd_design "c4tero_mb_soc"

# 1. Instantiate MicroBlaze processor
create_bd_cell -type ip -vlnv xilinx.com:ip:microblaze:10.0 microblaze_0

# 2. Run MicroBlaze automation (Microcontroller preset: 32KB BRAM, Debug module)
apply_bd_automation -rule xilinx.com:bd_rule:microblaze -config { \
    local_mem "32KB" \
    ecc "None" \
    cache "None" \
    debug_module "Debug Only" \
    axi_periph "1" \
    axi_intc "0" \
    clk "New Clocking Wizard (100 MHz)" \
} [get_bd_cells /microblaze_0]

# Configure Clocking Wizard for Single-Ended 100 MHz Clock (Basys-3 Oscillator)
set_property -dict [list CONFIG.PRIM_SOURCE {Single_ended_clock_capable_pin}] [get_bd_cells /clk_wiz_1]

# 3. Instantiate AXI UARTLite for serial communication with PC
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_uartlite:2.0 axi_uartlite_0
set_property -dict [list CONFIG.C_BAUDRATE {115200}] [get_bd_cells /axi_uartlite_0]

# 4. Instantiate C4TERO PUF AXI4-Lite Module Reference
create_bd_cell -type module -reference c4tero_puf_axi c4tero_puf_axi_0

# 5. Connect AXI interfaces automatically
apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { \
    Master "/microblaze_0 (Periph)" \
    Clk_x "Auto" \
} [get_bd_intf_pins /axi_uartlite_0/S_AXI]

apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config { \
    Master "/microblaze_0 (Periph)" \
    Clk_x "Auto" \
} [get_bd_intf_pins /c4tero_puf_axi_0/S_AXI]

# 6. Make external board connections
# Connect Single-Ended Clock
create_bd_port -dir I -type clk clk_100MHz
set_property CONFIG.FREQ_HZ 100000000 [get_bd_ports clk_100MHz]
connect_bd_net [get_bd_ports clk_100MHz] [get_bd_pins /clk_wiz_1/clk_in1]

# Connect Reset (Active-High button btnC on Basys-3)
create_bd_port -dir I -type rst reset_rtl
set_property CONFIG.POLARITY {ACTIVE_HIGH} [get_bd_ports reset_rtl]
connect_bd_net [get_bd_ports reset_rtl] [get_bd_pins /rst_clk_wiz_1_100M/ext_reset_in]
connect_bd_net [get_bd_ports reset_rtl] [get_bd_pins /clk_wiz_1/reset]

# Connect UART
make_bd_intf_pins_external [get_bd_intf_pins /axi_uartlite_0/UART]
set_property name usb_uart [get_bd_intf_ports UART_0]

# 7. Set PUF AXI Base Address to 0x44A00000 matching microblaze_app.c
set_property offset 0x44A00000 [get_bd_addr_segs {microblaze_0/Data/SEG_c4tero_puf_axi_0_reg0}]
set_property range 64K [get_bd_addr_segs {microblaze_0/Data/SEG_c4tero_puf_axi_0_reg0}]

# 8. Regenerate BD layout and validate
regenerate_bd_layout
validate_bd_design
save_bd_design

# 9. Generate HDL Wrapper
make_wrapper -files [get_files */c4tero_mb_soc.bd] -top
add_files -norecurse $proj_dir/mb_soc_proj.srcs/sources_1/bd/c4tero_mb_soc/hdl/c4tero_mb_soc_wrapper.v
update_compile_order -fileset sources_1

puts "=========================================================="
puts " MICROBLAZE SOC BLOCK DESIGN CREATED SUCCESSFULLY!"
puts " Base Address: 0x44A00000"
puts " Block Design: c4tero_mb_soc.bd"
puts " Wrapper: c4tero_mb_soc_wrapper.v"
puts "=========================================================="
exit
