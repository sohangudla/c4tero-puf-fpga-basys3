# C4TERO PUF on the Digilent Basys-3 (Artix-7 XC7A35T)

**Team project (Nov 2026):** C. Deepthi Sree, G. Sohan and K. R. Sujan Krishna, B.Tech ECE, Amrita School of Engineering, Bengaluru.

This repository holds the final version of the project: a re-implementation of the C4TERO PUF paper on a Basys-3 board, plus two novelties (a mirrored manual floorplan and XADC-triggered on-chip recalibration), measured on three boards. The earlier version (before the fixes) is kept in the Git history.

Quick results (3 Basys-3 boards, 27 Nov 2026):
* Manual floorplan raised uniqueness from 0.146 (automatic placement) to 0.562, with branch skew cut from 417 ps to 29 ps in post-route timing.
* Calibrated key: 0 errors in 38,400 key bits, uniformity 0.490.
* On-chip recalibration ran 6 times automatically on a board (46.6-51.9 degC) with 0 key errors; in simulation it cut wrong key bits at 70 degC from 15 to 3 of 128.

What is included: RTL (`rtl/`), constraints and floorplan (`constrs/`), Vivado scripts (`scripts/`), self-checking testbenches (`sim/`), host Python (`sw/`), Vivado reports (`reports/`), raw board data (`results/`), lab summary (`lab_results/`), figures (`screenshots/`), the report (`report/C4TERO_IEEE_Report.pdf`, anonymised review version) and both bitstreams.
Not included: the base paper PDF (copyright, see the reference below), the Vivado GUI project and build checkpoints (recreate them with `scripts/create_xpr_project.tcl` and the build script).

Base paper: F. Spagnolo, M. Vatalaro, S. Perri, F. Crupi, P. Corsonello, *"C4TERO: Configurable Cascaded Carry Chains for High Reliability TERO PUFs on FPGAs"*, IEEE TCSI, vol. 72, no. 2, pp. 561-572, Feb. 2025.

This project implements the paper's 64-cell / 128-bit C4TERO PUF and adds two novelties:

1. **Novelty 1: a fully manual, mirrored floorplan** of every primitive of all 64 cells, with one enable flip-flop per branch. The paper used a relative macro plus automatic placement. See section 2.
2. **Novelty 2: on-chip, key-consistent recalibration triggered by the XADC temperature/voltage monitor.** See section 3.

Both novelties were measured on three Basys-3 boards on 27 Nov 2026, alongside an automatic-placement build of the same netlist as the baseline. The results are in section 4a and `lab_results/`.

> Status labels used below: **Verified** = checked by simulation or by Vivado reports in this folder. **Model** = output of the behavioural simulation model, not silicon. **Measured** = Basys-3 board measurements (3 boards, `lab_results/`).

---

## 1. What is in the design

| Block | File | Notes |
|---|---|---|
| C4TERO cell | `rtl/c4tero_cell.v` | 4 x CARRY4, LUTs per Fig. 2. LUT INITs implement Table II exactly (all 16 rows checked). One `en` flip-flop and one "pass" LUT per branch. Nothing but the loops and the readout XOR touches the loop nets. |
| Array | `rtl/c4tero_array.v` | 64 cells, demux, 64:1 mux, Conf memory 128 x 4 bits as 4 x `RAM128X1S` (paper: 128 x 3 in 6 LUTs; the 4th bit `f` is the novelty's helper bit, +2 LUTs). |
| Measurement unit | `rtl/puf_meas.v` | N evaluations: `en` low 1 us, high for the waiting time (6 ms / 0.1 ms), 2-FF synchronised sample. |
| TMV11 | `rtl/tmv11.v` | Majority of 11 evaluations. |
| Host controller | `rtl/puf_controller.v` | UART protocol v2 (table in the file header and in `sw/uart_interface.py`). |
| XADC monitor (novelty) | `rtl/xadc_monitor.v` | Die temperature, VCCINT, VCCAUX every 10 ms, no external pins. |
| Calibration engine | `rtl/calib_engine.v` | (1) on-chip enrollment = paper Fig. 6, (2) key-consistent recalibration (novelty). |
| Top | `rtl/c4tero_puf_top.v` | Basys-3 buttons, switches, LEDs, 7-segment, UART. |

### Board controls
| Control | Function |
|---|---|
| btnC | reset |
| btnU | 100-evaluation toggle test, 7-seg shows the number of ones |
| btnL | on-chip enrollment (about 26 min at N = 500) |
| btnR | recalibrate now |
| btnD | automatic recalibration on/off (LED 4) |
| sw[5:0], sw[6], sw[9:7], sw[10] | cell, bit, Conf, use them for the toggle test |
| sw[15:14] | 7-seg: `C` toggle count, `t` die temperature in degC, `r` entries fixed by last recalibration, `P` engine progress |

## 2. Novelty 1: manual floorplan (paper Sec. III-A, Fig. 4)

`constrs/c4tero_floorplan.tcl` places every primitive of every cell (LOC + BEL), locks every LUT pin, and keeps all other logic out of the PUF columns with a pblock. The cell macro:

```
 CLBLL_L tile (up)                  INT_L | INT_R      CLBLM_R tile (down)
 SLICE_X(u), Y+1: CCup1 + lut5/lut7                    SLICE_X(d), Y+1: CCdown1 + lut5/lut7
 SLICE_X(u), Y  : CCup0 + en FF, pass, lut1/lut3       SLICE_X(d), Y  : CCdown0 + en FF, pass, lut1/lut3

 (u, d) = (5, 7), (37, 39), (41, 43)    both SLICEL
 Y = 2, 4, ..., 22, 26, ..., 48         (die-edge rows Y0/Y1 and the HCLK row skipped)
```

Column X0 (die edge) is never used: up branches are in X5, X37, X41 and down branches in X7, X39, X43.

The up and down branches mirror each other across the two switch matrices, as in Fig. 4a. `constrs/c4tero_route_order.tcl` applies the paper's routing order: (1) O0 -> LUT, (2) O2 -> MX3, (3) L1/L2, (4) en, (5) `route_design -preserve`. `scripts/measure_loop_delays.tcl` writes the per-cell net delays (`reports/loop_delays.rpt/.csv`).

`scripts/floorplan_explore.tcl` builds candidate floorplans with the same netlist and compares them (`reports/floorplan_comparison.txt`, `reports/loop_delays_<variant>.rpt`). Results (**Verified**, post-route STA, slow corner, 64 cells). The segment columns are the **per-cell mean of |up - down|**; the last column is the mean and the maximum over cells of the total branch skew:

| Floorplan | O0->LUT | O2->MX3 | L1 vs L2 | en | Total branch skew (mean / max) |
|---|---|---|---|---|---|
| **mirror_near (used)**: CLBLL_L \| CLBLM_R | **0 ps** | **0 ps** | **1 ps** | 28 ps | **29 / 36 ps** |
| mirror_lm: same tile type, CLBLM_L \| CLBLM_R (X13\|X15, X51\|X53) | 0 ps | 0 ps | 1 ps | 45 ps | 46 / 50 ps |
| mirror_far: other slice of CLBLL_L | 53 ps | 187 ps | 2 ps | 270 ps | 539 / 544 ps |
| same_clb: both branches in one CLB (like the old anchor script) | 53 ps | 188-197 ps | 46 ps | 298 ps | 530 / 829 ps |

Absolute delays of one branch (mirror_near, XC7A35T): O0->LUT 988 ps, O2->MX3 702 ps, L1 1078 ps, L2 1077 ps, en 1086 ps. The paper's Fig. 4b gives absolute delays on the larger XC7A100T (O0->LUT 814 ps, O2->MX3 582 ps, L1 638 ps, L2 639 ps). Those are not skews, and absolute numbers from two different dies are not directly comparable; what compares is the L1/L2 match (1 ps in both).

All three column pairs are the same tile pair (CLBLL_L | CLBLM_R, SLICEL on both sides; checked in `reports/device_map.txt`). The total skew is constant inside each pair and differs between them: 32 ps (X5|X7, cells 0-22), 20 ps (X37|X39, cells 23-45), 36 ps (X41|X43, cells 46-63). That is the 29 ps mean / 36 ps max. In every pair the up branch's `en` arrives later.

Two problems found and fixed along the way: one shared `en` net reached the two branches up to ~300 ps apart (now one `en` flip-flop per branch, placed in the branch's own slice), and cells on the die-edge rows Y0/Y1 routed differently (those rows are skipped). The remaining `en` skew is not caused by the tile type: the en routes use the same wires on both sides and the two flip-flops see the same clock arrival (4.859 ns), yet the left-side (INT_L) and right-side (INT_R) wires differ by about 30 ps. Using the same tile type on both sides (mirror_lm) made it worse (45 ps). Tried and rejected: a different LUT input pin for the up-branch `en` (`scripts/en_pin_explore.tcl`, `reports/loop_delays_enpin_*.rpt`; the `en` figures include the LUT's own input-to-output delay). Every other pin over-compensates: up minus down becomes -214 ps (A3), -222 ps (A4), -430 ps (A2), -636 ps (A5), against +28 ps on A1, because the pin choice also changes the route into the LUT. The steps are far too coarse for a 28 ps correction, so A1 is kept on both branches. Possible later, finer knob (not done; measure first): keep pin A1 on both branches and lengthen the down-branch `en` route by one extra PIP with directed routing (FIXED_ROUTE) inside the staged routing flow, a step of tens of ps instead of the 200+ ps of a pin change. Not yet tried: both branches on the same interconnect side (e.g. CLBLL_L | CLBLM_L), which removes the INT_L/INT_R difference but gives up the mirror symmetry of the loop nets. **What decides whether 29 ps is small enough: uniqueness, not uniformity.** Uniformity (bias inside one key) can be made to look right cosmetically, e.g. by mirroring the macro for half the array, without any cell becoming less layout-dominated. The pass criterion is the inter-chip Hamming distance from `sw/evaluate.py` over several boards, close to 0.5.

Prediction (simple model, not a measurement): a cell with systematic skew `s` and random process variation `X ~ N(0, sigma)` gives bit = sign(s + X), so uniformity `p = Phi(s/sigma)` and inter-chip HD `= 2p(1-p)`:

| s / sigma | uniformity | inter-chip HD |
|---|---|---|
| 0 | 0.50 | 0.50 |
| 0.4 | 0.66 | 0.45 |
| 1.0 | 0.84 | 0.27 |
| 1.45 (29 ps / 20 ps) | 0.93 | 0.14 |

So with sigma = 20 ps, 29 ps of skew predicts uniqueness around 0.14, and HD above 0.45 needs skew below about 8 ps. But sigma = 20 ps is the behavioural model's assumption, not a measurement. One campaign measures it: `sigma ~ s / Phi^-1(measured uniformity)` with s = 29 ps from STA (the `en` direction is the same in every cell, so the bias has a known sign). If sigma comes out much larger than 20 ps, 29 ps is already fine; if uniformity is near 0.93 and uniqueness near 0.14, the remaining `en` skew is the blocker and the same-interconnect-side floorplan is worth trying.

Measured (section 4a): the uniformity was 0.492, much closer to 0.5 than the sigma = 20 ps model predicts, so sigma appears larger than assumed. But the per-group test with three boards is unresolved, so whether the remaining 20-36 ps matters is still open.

## 3. Novelty 2: key-consistent on-chip recalibration

The paper calibrates once, at 25 degC and 1.0 V. In this design the XADC watches the die temperature and VCCINT. When either moves beyond a threshold (default 10 degC / 30 mV, settable over UART), the engine re-checks every one of the 128 key bits:

1. 64 evaluations at the short 0.1 ms wait (the paper's test for marginal cells). Stable bits are left alone.
2. For an unstable bit, the old value `b` is the majority of 15 evaluations at 6 ms; if the majority is weak, the bit is reported as failed and left unchanged.
3. The other Confs of that cell are tried in ascending-beta order (skipping the Conf already used by the cell's other bit). The first one that is stable at both waits gives the new value `b'`.
4. The Conf memory entry becomes `{f XOR b XOR b', new Conf}`. The key bit is `response XOR f`, so it keeps its enrolled value. The key itself is never stored; `f` is one public helper bit per entry, kept in the same soft memory as the paper's Conf.

Limits, stated plainly:
* A bit can only be rescued while its old value can still be read (step 2). The engine has to run *as* the temperature changes. A sudden large jump can carry a cell straight across to the opposite stable value, and that cannot be detected without storing the key.
* `f` tells an attacker whether two Confs of a cell agree, which can leak a little information per re-configured bit.
* The Basys-3 cannot vary VCCINT, and the part is rated 0-85 degC (commercial grade), so the hardware test is a warm-up from room temperature.

Simulation result (**Model**, `sim/tb_puf_top.v`, 64 cells, 25 -> 70 degC in 5 degC steps): 

| | HD between the 25 degC key and the 70 degC key |
|---|---|
| no recalibration | 15 / 128 bits |
| XADC-triggered recalibration (9 runs, 15 entries re-configured, 4 could not be fixed) | 3 / 128 bits |

These depend on the model's assumed drift (0.3 ps/degC per Conf, i.e. about 13.5 ps from 25 to 70 degC, plus 1 ps noise) and are only evidence that the logic works as designed. The drift is smaller than the 29 ps systematic skew of section 2, so the share of bits that flip depends heavily on the assumed per-cell process variation (20 ps sigma); with better-balanced cells the numbers will change.

## 4. Verification

| Check | How | Result |
|---|---|---|
| LUT INITs vs Table II | independent decode of all 8 INITs | **Verified**, 16/16 rows |
| Conf memory, demux, mux | `sim/tb_c4tero_array.v` (self-checking) | **Verified** PASS |
| Whole design via UART | `sim/tb_puf_top.v` (self-checking: 26 checks plus a Fig. 6 comparison on every cell) | **Verified** PASS |
| On-chip enrollment = Fig. 6 | testbench reference + `python sw/calibration.py --check-dump ...` | **Verified**, 64/64 cells identical |
| XADC readout | unisim XADC model with `sim/xadc_stim.txt` | **Verified** (25.0 degC -> code 2423, 1.00 V -> 1365) |
| Loop balance after routing | `reports/loop_delays.rpt` | **Verified** in STA (see section 2) |
| PUF metrics on silicon | `sw/campaign.py`, `sw/evaluate.py` | **Measured**, 3 boards (section 4a) |
| Novelty 1 on silicon | automatic-placement bitstream, native keys, 3 boards | **Measured** (section 4a) |
| Novelty 2 on silicon | `sw/drift_test.py`, board 3 | **Measured**, 35-52 degC only (section 4a) |

### 4a. Board results (27 Nov 2026, 3 Basys-3 boards, **Measured**)

| Metric | Automatic placement, native | Manual floorplan, native | Manual, calibrated | Paper [1] native |
|---|---|---|---|---|
| Uniqueness | 0.146 | 0.562 | 0.531 | 0.491 |
| Uniformity | 0.365 | 0.492 | 0.490 | 0.477 |
| BER | 0.67 % | 1.88 % | 0.000 % (0 errors in 38,400 bits) | 3.07 % |
| Unstable bit ratio | 3.4 % | 12.2 % | 0 % | 18.9 % |

* Every cell had stable configurations on all boards (64/64 + 64/64).
* **Only three boards**, so each uniqueness value rests on three board pairs. The spread is about +-0.03 if bits were independent, and larger in practice, so treat the values as preliminary. The automatic-vs-manual gap (0.146 vs 0.562) is far larger than that uncertainty.
* **The skew-group test is unresolved.** The 20 / 32 / 36 ps groups gave uniformity 0.558 / 0.478 / 0.426 (+-0.04 to 0.05), and the 20 ps group was not the least biased. Three boards cannot show whether the remaining enable skew matters, or rule it out.
* **Novelty 2 drift test, board 3:**
  * Recalibration off, 34.9 -> 43.7 degC: key errors 0/128.
  * Recalibration on (2 degC threshold), 46.6 -> 51.9 degC: 6 automatic recalibrations, key errors 0/128.
  * So the trigger and engine work on silicon and do not disturb the key. No heat source was available, so the error *reduction* over a large swing is shown only by the model above.
* **Raw data:** in `results/b1..b3`, `results/b1_auto..b3_auto` (copied from the lab laptop on 29 Nov 2026). `sw/evaluate.py` on them reproduces every number above exactly.
* **Machine-learning attack** (`sw/ml_attack.py`, as in the base paper): logistic regression predicts the responses with 57.0 % accuracy against a 55.1 % guess baseline (paper: 52 %); training on one board and testing on another gives 49.9 % (no cloning). A per-cell model reaches 64.8 %, and the two bits of one cell agree in 61-66 % of cells, so the key holds about 123 of 128 bits of entropy. Details: `results/ml_attack.md`.

The cell's hardware loops cannot be simulated *functionally* (zero-delay combinational loop). A post-implementation timing simulation with back-annotated delays (SDF) can show the real transient oscillation; it has **not** been run yet and would be the simulation evidence that the routed cells oscillate and collapse. RTL simulation uses a behavioural model (`C4TERO_BEHAV_SIM`) that implements the paper's statistical model, eqs. (1)-(4), with a random mismatch per cell and per Conf. Its numbers are not silicon results.

## 5. How to run

```bat
:: simulations (PASS/FAIL printed at the end)
vivado -mode batch -nojournal -nolog -source scripts/run_sim.tcl -tclargs tb_puf_top
vivado -mode batch -nojournal -nolog -source scripts/run_sim.tcl -tclargs tb_c4tero_array

:: bitstream + reports (about 10 min)
vivado -mode batch -nojournal -nolog -source scripts/build.tcl

:: on each board (pyserial needed: pip install pyserial)
python sw\uart_interface.py --port COM4 ping
python sw\campaign.py --port COM4 --board board1       :: about 30 min per board
python sw\evaluate.py results\board1 results\board2 results\board3
:: automatic-placement boards: give the matching delay file (the skew used by the model is its mean, 417 ps)
python sw\evaluate.py results\b1_auto results\b2_auto results\b3_auto --delays reports\loop_delays_auto.csv
python sw\drift_test.py --port COM4 --board board1 --mode off   :: warm the board, Ctrl+C
python sw\drift_test.py --port COM4 --board board1 --mode on
```

The Conf memory is volatile. Save it after calibration with `uart_interface.py dump-conf` and reload it after power-up with `load-conf` (it is public helper data, like in the paper).

## 6. Resources (Vivado 2018.2, routed)

From `reports/utilization.rpt`, `reports/utilization_hier.rpt` and `reports/timing_summary.rpt` (**Verified**):

| Part | LUTs | FFs | Other | Paper |
|---|---|---|---|---|
| 64 cells | 640 (10 per cell) | 128 (2 en FFs per cell) | 256 CARRY4 | |
| Array logic (demux, mux) | 95 | 0 | | (included above) |
| Conf memory 128 x 4 | 8 (4 x RAM128X1S) | 0 | | 6 LUTs for 128 x 3 |
| **Whole array (cells + demux/mux + Conf memory)** | **743** | **128** | 256 CARRY4 | **535 LUTs, 0 FFs, 256 CCs** |
| Same, counted the paper's way (no pass LUTs, no en FFs, 3-bit Conf memory) | 512 + 95 + 6 = 613 | 0 | | 535 |
| TMV11 (this build, post-route) | 9 | 10 | | 6 LUTs, 10 FFs (the earlier version synthesised to 11 LUTs) |
| Calibration engine (novelty) | 374 | 308 | | n/a |
| XADC monitor (novelty) | 74 | 67 | 1 XADC | n/a |
| Measurement unit, UART controller, UART, display, buttons, top | 816 | 640 | 1 DSP48 | MicroBlaze system in the paper |
| **Total** | **1981 (9.5 %)** | **1153 (2.8 %)** | | |

The rows add up to the totals (LUTs 640+95+8+9+374+74+816 = 2016 sites counted per module vs 1981 packed; FFs 128+10+308+67+640 = 1153). The DSP48 is the `temp_code * 504` multiply that converts the XADC code to degC for the 7-segment display (`rtl/c4tero_puf_top.v`); it is display-only and could be replaced by a lookup.

Each cell uses 2 more LUTs (the explicit "pass" LUTs) and 2 FFs (one `en` flip-flop per branch) than the paper's count. Both are there to make the two branches identical; they are the price of the 29 ps skew above.

Timing: all constraints met, WNS +0.567 ns at 100 MHz (the previous build failed by -10 ns on the unsynchronised response path). Routing: 0 errors. DRC: warnings only. Power estimate: 0.119 W total (Vivado, low confidence; no activity file).

## 7. Folder map

```
rtl/        Verilog sources (c4tero_puf_axi.v = optional MicroBlaze wrapper, not in the UART build)
constrs/    basys3_master.xdc, c4tero_floorplan.tcl, c4tero_route_order.tcl, c4tero_mb_soc.xdc
sim/        self-checking testbenches, xadc_stim.txt
scripts/    build.tcl, run_sim.tcl, floorplan_explore.tcl, measure_loop_delays.tcl, device_map.tcl
sw/         uart_interface.py, campaign.py, calibration.py, metrics.py, evaluate.py, drift_test.py
reports/    build reports (utilization, timing, power, DRC, loop delays, floorplan comparison)
results/    board measurements of 27 Nov 2026 (raw data), evaluation and ML-attack outputs
lab_results/ lab results of 27 Nov 2026 transcribed from the terminal output, drift logs, lab figures
../IEEE_Paper_Implementation/  the earlier version (before the fixes and novelties)
mb_soc_proj/ optional MicroBlaze block design (bitstream not built: the SDK is not installed)
c4tero_puf_gui/ Vivado GUI project (open_vivado_gui.bat); floorplan + routing order run as place/route hooks
```

## 8. Report and screenshots

* `report/C4TERO_IEEE_Report.docx`: end-semester report in IEEE two-column format. It has the Amrita affiliation,
  measured board results (Tables V-VII), Future Scope, Acknowledgment and 17 references (11 Amrita-affiliated).
  Rebuild: `python report/make_report.py`; it reads `lab_results/`.
* `report/evaluation_final.pptx`: final-evaluation slides (14), built on the evaluation I template by
  `python report/make_final_ppt.py`.
* `screenshots/`: every figure used in the report. `vivado/` holds screenshots taken in Vivado, `generated/` holds
  figures drawn by scripts from Vivado data. `screenshots/README.md` says what each image shows, how it was made
  and which figure it is in the report.
* `LAB_STEPS.md`: step-by-step commands for the laptop checks and the Basys-3 lab session.
