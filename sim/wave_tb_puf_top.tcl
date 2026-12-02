# XSim batch commands: record selected signals of tb_puf_top into waves.vcd
# (used by scripts/run_sim.tcl when called with the extra argument "wave")
open_vcd waves.vcd
log_vcd /tb_puf_top/env_temp
log_vcd /tb_puf_top/RsRx
log_vcd /tb_puf_top/RsTx
log_vcd /tb_puf_top/dut/u_xadc/temp_code
log_vcd /tb_puf_top/dut/u_engine/drift
log_vcd /tb_puf_top/dut/u_engine/busy
log_vcd /tb_puf_top/dut/u_engine/st_events
log_vcd /tb_puf_top/dut/u_engine/st_fixed
log_vcd /tb_puf_top/dut/u_engine/progress
log_vcd /tb_puf_top/dut/u_ctrl/auto_en
log_vcd /tb_puf_top/dut/u_meas/busy
log_vcd /tb_puf_top/dut/u_meas/arr_en
log_vcd /tb_puf_top/dut/u_meas/arr_resp
log_vcd /tb_puf_top/dut/u_meas/resp_sync
log_vcd /tb_puf_top/dut/u_meas/smp_valid
log_vcd /tb_puf_top/dut/u_meas/ones
log_vcd /tb_puf_top/dut/arr_chal
log_vcd /tb_puf_top/dut/eff_conf
run all
close_vcd
quit
