##=============================================================================
## File: c4tero_mb_soc.xdc
## Description: Physical Constraints for MicroBlaze SoC C4TERO PUF
## Target Board: Digilent Basys-3 (Artix-7 XC7A35TCPG236-1)
## Top Module: c4tero_mb_soc_wrapper
##=============================================================================

## Clock signal (100 MHz from Basys-3 oscillator to clk_100MHz)
set_property PACKAGE_PIN W5 [get_ports clk_100MHz]
set_property IOSTANDARD LVCMOS33 [get_ports clk_100MHz]

## Reset button (Center push button btnC, Active-High)
set_property PACKAGE_PIN U18 [get_ports reset_rtl]
set_property IOSTANDARD LVCMOS33 [get_ports reset_rtl]

## USB-UART Interface (FTDI bridge to host PC)
## usb_uart_rxd: Host PC -> FPGA Rx (Pin B18)
set_property PACKAGE_PIN B18 [get_ports usb_uart_rxd]
set_property IOSTANDARD LVCMOS33 [get_ports usb_uart_rxd]

## usb_uart_txd: FPGA Tx -> Host PC (Pin A18)
set_property PACKAGE_PIN A18 [get_ports usb_uart_txd]
set_property IOSTANDARD LVCMOS33 [get_ports usb_uart_txd]

## Configuration Voltage Settings for Basys-3 Artix-7
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

## TERO loops are intentional combinational loops
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hierarchical -filter {NAME =~ *u_cell/loop_L1}]
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hierarchical -filter {NAME =~ *u_cell/loop_L2}]
set_property SEVERITY {Warning} [get_drc_checks LUTLP-1]
