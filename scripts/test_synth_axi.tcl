# Test synthesis of c4tero_puf_axi.v
set_part xc7a35tcpg236-1
read_verilog rtl/c4tero_cell.v
read_verilog rtl/c4tero_array.v
read_verilog rtl/tmv11.v
read_verilog rtl/c4tero_puf_axi.v
synth_design -top c4tero_puf_axi -part xc7a35tcpg236-1 -mode out_of_context
puts "AXI SYNTHESIS PASSED SUCCESSFULLY!"
exit
