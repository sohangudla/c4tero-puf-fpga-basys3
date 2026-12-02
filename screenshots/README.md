# Screenshots and figures (for the report, slides and viva)

All images used in `report/C4TERO_IEEE_Report.docx`. To replace one, save the new image under the **same
file name** and run `python report/make_report.py`; the report picks it up.

## `vivado/`: screenshots taken in Vivado 2018.2 (project `c4tero_puf_gui`, routed checkpoints in `build/`)

| File | What it shows | How it was made | In report |
|---|---|---|---|
| `01_top_level_schematic.png` | whole system: UART, controller, measurement unit, array, TMV11, calibration engine, XADC monitor | Open Elaborated Design, Schematic | Fig. 10 (appendix) |
| `02_c4tero_cell_schematic.png` | one C4TERO cell: 4 CARRY4, LUT5/LUT3 configuration LUTs (Table II), 2 pass LUTs, 2 per-branch `en` flip-flops | Netlist, `u_array/gen_cells[5].u_cell`, right-click Schematic | Fig. 1 |
| `03_waveform_novelty2_recalibration.png` | **Novelty 2**: die temperature 25 to 70 C, XADC reading 2423 to 2788, drift pulses, 9 automatic recalibrations | `tb_puf_top` behavioural simulation, Tcl `add_wave` list, `run 170 ms`, zoom 112-162 ms | Fig. 7 |
| `04_waveform_puf_evaluation.png` | one cell measured repeatedly: `en` pulse, PUF output, sample strobe, count of ones (stable 0) | same simulation, zoom 15-58 us | Fig. 2 |
| `05_device_view_floorplan.png` | whole chip with the PUF pblock columns | `open_checkpoint build/post_route.dcp`, Device view | Fig. 11 (appendix) |
| `06_timing_summary.png` | all timing met at 100 MHz, WNS 0.567 ns, 0 failing endpoints | `report_timing_summary -name timing_manual` | Fig. 8 |
| `07_utilization_hierarchy.png` | LUT/FF per module: array 743, engine 374, XADC 74, total 1981 / 1153 | `report_utilization -name util_manual`, Hierarchy | Fig. 9 |
| `08_utilization_text.png` | same as 07, text form | `report_utilization -hierarchical -hierarchical_depth 1` | backup, not used |
| `09_loop_delays_auto_vs_manual.png` | **Novelty 1**: per-cell delays, automatic (all different, mean skew 417 ps) vs manual (identical, L1/L2 1078/1077 ps, mean 29 ps) | Tcl prints `reports/loop_delays_auto.rpt` and `reports/loop_delays.rpt` | Fig. 3 |

## `generated/`: drawn by scripts from Vivado data (no GUI)

| File | What it shows | Made by | In report |
|---|---|---|---|
| `placement.png` | manual floorplan: 64 cells in mirrored columns, zoom on cell 5 | `scripts/export_placement.tcl` + `sw/plot_placement.py` | Fig. 4 |
| `placement_auto.png` | automatic placement of the same netlist: cells scattered | same, on `build/post_route_auto.dcp` | Fig. 5 |
| `cell5_routing.png` | cell 5: CARRY4 tiles and routed L1/L2/en nets, manual vs automatic (like paper Fig. 4a) | `scripts/export_cell_route.tcl` + `sw/plot_cell_route.py` | Fig. 6 |
| `wave_1_uart_ping.png` | host sends 0xFF, PUF answers 0xC4 | `scripts/run_sim.tcl ... wave` + `sw/plot_waves.py` | not used |
| `wave_2_evaluations.png` | same as vivado/04, drawn from the VCD | same | not used (Vivado version used) |
| `wave_3_full_run.png` | whole test: enrollment, key reads, temperature ramp | same | not used |
| `wave_4_recalibration.png` | same as vivado/03, drawn from the VCD | same | not used (Vivado version used) |

## Key numbers these images support

| Claim | Number | Image |
|---|---|---|
| Floorplan: loops matched | L1/L2 = 1078/1077 ps in all 64 cells | vivado/09, generated/cell5_routing |
| Floorplan: branch skew | 417 ps (automatic) vs 29 ps (manual), mean over 64 cells | vivado/09, report Table I |
| Recalibration: key errors 25 to 70 C (simulation model) | 15/128 without vs 3/128 with | vivado/03, report Table II |
| Timing | WNS +0.567 ns, all met | vivado/06 |
| Resources | array 743 LUTs, novelty blocks 448 LUTs | vivado/07 |

Still to add after the lab (Friday): board photos (7-segment showing `t` temperature and `C` toggle count),
terminal output of `sw/evaluate.py` and `sw/drift_test.py`. Put them in a new folder `screenshots/board/`.
