#==============================================================================
# run_sim.tcl - compile and run a self-checking RTL testbench with XSim
# Usage (from the project folder):
#   vivado -mode batch -nojournal -nolog -source scripts/run_sim.tcl -tclargs tb_puf_top
#   vivado -mode batch -nojournal -nolog -source scripts/run_sim.tcl -tclargs tb_c4tero_cell
#   vivado -mode batch -nojournal -nolog -source scripts/run_sim.tcl -tclargs tb_c4tero_array
# The cells use the behavioural model (C4TERO_BEHAV_SIM); XADC, RAM128X1S and
# the other primitives come from the Xilinx unisim library.
# Output: sim/run/<tb>/ (logs, enroll_dump.txt) and a PASS/FAIL line.
#==============================================================================

set tb [lindex $argv 0]
if {$tb eq ""} { set tb tb_puf_top }

set root    [file normalize [pwd]]
set rundir  [file join $root sim run $tb]
file mkdir $rundir
file copy -force [file join $root sim xadc_stim.txt] $rundir
cd $rundir

set srcs {}
foreach f {uart_rx uart_tx seg7_display debounce tmv11 c4tero_cell c4tero_array
           puf_meas xadc_monitor calib_engine puf_controller c4tero_puf_top} {
    lappend srcs [file join $root rtl $f.v]
}
lappend srcs [file join $root sim $tb.v]
set glbl [file join $::env(XILINX_VIVADO) data verilog src glbl.v]

set defs [list -d C4TERO_BEHAV_SIM -d C4TERO_TEMP_SRC=$tb.env_temp]
if {$tb ne "tb_puf_top"} { set defs [list -d C4TERO_BEHAV_SIM] }

puts ">> xvlog $tb"
exec xvlog {*}$defs {*}$srcs $glbl -log xvlog.log
puts ">> xelab $tb"
set dbg [expr {[lindex $argv 1] eq "wave" ? {-debug typical} : {}}]
exec xelab {*}$dbg -L unisims_ver -L secureip -timescale 1ns/1ps -snapshot ${tb}_snap \
     work.$tb work.glbl -log xelab.log
puts ">> xsim $tb"
# second argument "wave": also record a VCD waveform (sim/wave_<tb>.tcl lists the signals)
set wave [expr {[lindex $argv 1] eq "wave" && [file exists [file join $root sim wave_$tb.tcl]]}]
if {$wave} {
    file copy -force [file join $root sim wave_$tb.tcl] wave.tcl     ;# no spaces in the path xsim sees
    catch {exec xsim ${tb}_snap -tclbatch wave.tcl -log xsim.log} msg
    puts ">> waveform written: [file join $rundir waves.vcd]"
} else {
    catch {exec xsim ${tb}_snap -runall -log xsim.log} msg
}

set fp [open xsim.log r]; set log [read $fp]; close $fp
if {[regexp {RESULT: PASS} $log]} {
    puts "SIMULATION $tb: PASS"
} else {
    puts "SIMULATION $tb: FAIL (see [file join $rundir xsim.log])"
}
cd $root
