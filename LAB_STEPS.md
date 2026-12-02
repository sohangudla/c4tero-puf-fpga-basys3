# Lab steps (command line only, no Vivado GUI)

Open **Command Prompt** in this folder (`IEEE_Paper_With_Novelties`). In every command below,
`VIV` means `C:\Xilinx\Vivado\2018.2\bin\vivado.bat` and `PY` means
`"C:\Program Files\ANSYS Inc\ANSYS Student\v252\commonfiles\CPython\3_10\winx64\Release\python\python.exe"`
(this Python has numpy and matplotlib). For the board scripts use your normal `python` after `python -m pip install --user pyserial`.

---

## Part 1: on the laptop, before the lab (about 30 min)

| # | Command | What you should see | Screenshot |
|---|---|---|---|
| 1 | `VIV -mode batch -nojournal -nolog -source scripts/run_sim.tcl -tclargs tb_c4tero_array` | `SIMULATION tb_c4tero_array: PASS` | terminal |
| 2 | `VIV -mode batch -nojournal -nolog -source scripts/run_sim.tcl -tclargs tb_puf_top wave` (about 4 min) | `SIMULATION tb_puf_top: PASS` | terminal |
| 3 | `type sim\run\tb_puf_top\xsim.log` | the `pass:` lines, `NO recalibration = 15 / 128`, `WITH on-chip recalibration = 3 / 128`, `RESULT: PASS` | terminal (scroll) |
| 4 | `PY sw\plot_waves.py sim\run\tb_puf_top\waves.vcd --out results\waves` | 4 PNG files saved | — |
| 5 | open `results\waves\` | the **waveforms for ma'am** (below) | the 4 PNGs |
| 6 | `type reports\loop_delays.rpt` and `type reports\loop_delays_auto.rpt` | last lines: **29 ps** (manual) vs **417 ps** (automatic) | both terminals |
| 7 | open `results\placement\placement.png` and `placement_auto.png` | neat mirrored columns vs scattered cells | both PNGs |
| 8 | `type reports\timing_summary.rpt` (look for WNS) | WNS `0.567`, no failing endpoints | terminal |
| 9 | `type reports\utilization_hier.rpt` | u_array 743, u_engine 374, u_xadc 74 LUTs | terminal |

The bitstreams are already built: `c4tero_puf_top.bit` (manual floorplan, with novelties) and
`c4tero_puf_top_auto.bit` (automatic placement, the "existing" baseline). To rebuild:
`VIV -mode batch -nojournal -nolog -source scripts/build.tcl` (and `-tclargs auto` for the baseline), about 8 min each.

### The waveforms (all from simulation, times scaled: 6 ms shown as 4 us)
| File | Shows |
|---|---|
| `wave_1_uart_ping.png` | host sends 0xFF, PUF answers 0xC4 |
| `wave_2_evaluations.png` | en pulse, PUF response, 2-FF synchronised sample, count of ones |
| `wave_3_full_run.png` | the whole test: enrollment, key reads, temperature ramp |
| `wave_4_recalibration.png` | **novelty**: each 5 C step, XADC code rises, drift, engine runs, counter 1..9 |

---

## Part 2: in the lab with the Basys-3 (about 90 min for 3 boards)

Do this for each board, `b1`, `b2`, `b3`. Find the COM port in Device Manager, Ports (for example COM4).

| # | Command | Expected | Screenshot / photo |
|---|---|---|---|
| 1 | `VIV -mode batch -nojournal -nolog -source scripts/program_board.tcl -tclargs c4tero_puf_top.bit` | `>> programmed c4tero_puf_top.bit` | terminal |
| 2 | `python sw\uart_interface.py --port COM4 ping` | `PUF controller found` | terminal |
| 3 | `python sw\uart_interface.py --port COM4 xadc` | die temperature about 30-45 C | terminal |
| 4 | board: sw15 = 0, sw14 = 1 | 7-segment shows `t` and the temperature | **photo** |
| 5 | board: switches down, press btnU | 7-segment shows `C` and a count 0..100 | **photo** |
| 6 | `python sw\campaign.py --port COM4 --board b1` (about 30 min) | progress per cell, `saved to results/b1/` | terminal at the end |
| 7 | (first board only) `python sw\drift_test.py --port COM4 --board b1 --mode off`, warm the board slowly with a hair dryer, Ctrl+C | lines with temperature and `HD to reference` | terminal |
| 8 | let it cool, repeat 7 with `--mode on` | same, with `events` counting up | terminal |

**Novelty 1 (floorplan) comparison:** program `c4tero_puf_top_auto.bit` on each board and run
`python sw\campaign.py --port COM4 --board b1_auto --native-only` (about 2 min per board; also `b2_auto`, `b3_auto`).
Evaluate with `python sw\evaluate.py results1_auto results2_auto results3_auto --delays reports\loop_delays_auto.csv`
and compare its native uniqueness with the manual boards (`b1`, `b2`, `b3`).

**Novelty 2 (recalibration) comparison:** steps 7 and 8 above (`drift_test.py --mode off`, then `--mode on`).

Keep the die below 75 C (the chip is rated to 85 C).

---

Save the board photos and terminal screenshots into `screenshots/board/` (see `screenshots/README.md`).

## Part 3: after the lab

```
python sw\evaluate.py results\b1 results\b2 results\b3
python report\make_report.py
```
The first prints the results table (uniqueness, BER, uniformity, implied sigma) and the **skew-group
table**: the cells of the three column pairs have known skews of 20, 32 and 36 ps, so the same run tests whether
skew drives the bias (the 20 ps group should be clearly less biased) and gives three separate sigma estimates.
For boards measured with the automatic bitstream add `--delays reports/loop_delays_auto.csv`. The second rebuilds
`report\C4TERO_IEEE_Report.docx` with Table IV filled in. Send the `results\` folder if anything looks wrong.

Note: `scripts/program_board.tcl` has not been tried on a board yet (no board here). If it fails, program the
board once from Vivado Hardware Manager and continue with step 2.
