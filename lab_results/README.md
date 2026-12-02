# Lab results: Basys-3 boards, 27 Nov 2026

Three Basys-3 boards (XC7A35T), room temperature, measured with `sw/campaign.py`, `sw/evaluate.py` and
`sw/drift_test.py`. The values here are transcribed from the terminal output of the lab session. The raw
per-board key files are in the `results\` folder on the lab laptop (`E:\hst_final\C4TERO_lab_kit\C4TERO_lab_kit\results`).

| Board | COM port | Stable configurations | Die temperature |
|---|---|---|---|
| b1 | COM3 | 64/64 + 64/64 | 39.6–39.9 °C |
| b2 | COM6 | 64/64 + 64/64 | 31.5–32.6 °C |
| b3 | COM4 | 64/64 + 64/64 | 33.2–35.7 °C |

## 1. Base paper results (manual floorplan bitstream, 3 boards)

| Metric | Native | Calibrated | Cal. + TMV11 | Paper [1] native |
|---|---|---|---|---|
| BER | 1.88 % | **0.000 %** (0 errors / 38,400 bits) | 0.000 % | 3.07 % |
| Unstable bit ratio | 12.2 % | **0 %** | 0 % | 18.9 % |
| Uniqueness | 0.562 | **0.531** | 0.531 | 0.491 |
| Uniformity | 0.492 | 0.490 | 0.490 | 0.477 |
| Shannon entropy | 0.989 | 0.997 | 0.997 | 0.9985 |
| ACF lags outside 95 % bound | 2.6 % | 3.1 % | 3.1 % | within bound |

How the numbers settled as boards were added (`progression_manual.csv`): uniqueness 0.617 (2 boards) → 0.562 (3 boards).

## 2. Novelty 1: manual floorplan vs automatic placement (native keys, 3 boards each)

| Metric | Automatic (existing) | **Manual (novelty)** | Ideal |
|---|---|---|---|
| Uniqueness | 0.146 | **0.562** | 0.5 |
| Uniformity | 0.365 | **0.492** | 0.5 |
| Entropy | 0.945 | **0.989** | 1 |
| ACF lags outside bound | 7.8 % | **2.6 %** | < 5 % |
| BER | 0.67 % | 1.88 % | 0 |
| Mean branch skew (STA) | 417 ps | **29 ps** | 0 |

With automatic placement the routing skew is the same on every chip, so it decides the bit, and the three boards give
almost the same key. Its low BER has the same cause: the bits are stable because they are fixed by the layout.

Skew groups of the manual floorplan (`evaluation_groups_manual.csv`): uniformity 0.558 (20 ps), 0.478 (32 ps),
0.426 (36 ps), each +-0.04 to 0.05. The 20 ps group is not the least biased, but the differences are within about
two standard errors. **The test is unresolved:** it neither shows an effect of the residual skew nor rules one out.
More boards are needed.

Caution: three boards give only three board pairs. Each uniqueness value is preliminary (about +-0.03 if bits were
independent, larger in practice), but the 0.146 vs 0.562 gap is far beyond that.

## 3. Novelty 2: XADC-triggered recalibration (board 3)

| Run | Temperature | Automatic recalibrations | Key errors |
|---|---|---|---|
| Recalibration off | 34.9 → 43.7 °C | 0 | 0/128 |
| Recalibration on (2 °C threshold) | 46.6 → 51.9 °C | **6** | 0/128 |

The trigger and engine work on silicon and keep the key unchanged. The key was already stable over this range, so
the error *reduction* over a large swing (15 → 3 of 128 bits from 25 to 70 °C) is from simulation only. No heat
source was available.

## Files

| File | Content |
|---|---|
| `evaluation_manual.csv` | Table 1 (read by `report/make_report.py`) |
| `evaluation_auto.csv` | automatic-placement native metrics |
| `evaluation_groups_manual.csv` | skew-group analysis |
| `progression_manual.csv` | metrics after 1, 2, 3 boards |
| `boards.csv` | ports, stable configurations, temperatures |
| `drift_off_b3.csv`, `drift_on_b3.csv` | drift-test samples (time, temperature, recalibrations, key errors) |
| `terminal_logs/` | terminal output of the evaluations, a campaign and the drift tests |
| `figures/lab_manual_vs_auto.png`, `figures/lab_drift_b3.png` | report figures (`python lab_results/make_lab_figures.py`) |

Notes: b2_auto and b3_auto were first run with the manual bitstream by mistake. Both were re-run with the automatic
bitstream, and the numbers above are from the re-runs. The two drift runs ended or were interrupted by a USB
disconnect or Ctrl+C. The samples were saved line by line, so none were lost.
