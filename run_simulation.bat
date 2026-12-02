@echo off
rem Runs the self-checking XSim testbenches (behavioural cell model).
call C:\Xilinx\Vivado\2018.2\bin\vivado.bat -mode batch -nojournal -nolog -source scripts\run_sim.tcl -tclargs tb_puf_top
call C:\Xilinx\Vivado\2018.2\bin\vivado.bat -mode batch -nojournal -nolog -source scripts\run_sim.tcl -tclargs tb_c4tero_array
pause
