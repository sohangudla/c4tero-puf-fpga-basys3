# C4TERO PUF Implementation on Digilent Basys-3 (Artix-7 XC7A35T)

**Reference Paper:**  
F. Spagnolo, M. Vatalaro, S. Perri, F. Crupi, and P. Corsonello, *"C4TERO: Configurable Cascaded Carry Chains for High Reliability TERO PUFs on FPGAs"*, **IEEE Transactions on Circuits and Systems—I: Regular Papers**, vol. 72, no. 2, pp. 561–572, February 2025.

---

## 1. Project Overview & Architecture

This repository contains the complete, verified FPGA implementation and evaluation suite for the C4TERO PUF targeting the **Digilent Basys-3** development board (`XC7A35T-1CPG236C`).

### Key Features Implemented:
1. **64-Cell C4TERO Array:** Each cell features two cross-coupled branches built from cascaded `CARRY4` primitives, external `LUT6_2` and `LUT3` elements implementing 3 inverting stages across all 8 configurations (`Conf[2:0]` per Table II).
2. **Exact Table II & Hardware INIT Verification:**
   - Evaluated and verified against Figure 2 VHDL primitives (`LUT3` INIT `8'h5C` and `LUT6_2` INIT `64'h8C8C8C8C...`).
   - Symmetrical branch inversions for all 8 configurations mathematically proven.
3. **Automated 5-Stage Balanced Routing:** Sourced via `constrs/c4tero_p&r.tcl` to guarantee deterministic delays ($L_1 \approx L_2$) without manual hand-routing.
4. **Anchor Placement:** Sourced via `constrs/anchor_cells.tcl` placing 64 cells in a contiguous 2x2 slice grid (`SLICE_X0..X15 Y20..Y35`).
5. **128-Bit Key Generation (2 Bits Per Cell):**
   - **Bit 1 ($OC[i]$):** Lowest instability ($\alpha = 0$).
   - **Bit 2 ($OC[i+64]$):** Lowest physical correlation ($\beta$ matrix) relative to Bit 1 with minimum instability.
6. **Soft-Configuration Memory:** $128 \times 3$-bit configuration stored in 6 LUTs operating as distributed RAM (`RAM128X1D`, re-calibratable in the field to mitigate chip aging).
7. **Temporal Majority Voting (TMV11):** 11 consecutive evaluations majority voter (costs only 6 LUTs and 10 FFs).
8. **Dual Deployment Modes Provided:**
   - **Option A (Plug-and-Play Bitstream):** Standalone Verilog FSM (`puf_controller.v`) + UART transceiver + 7-segment display driver. Consumes only 883 LUTs (524 LUTs PUF core), 0 BRAMs, ready to program via `c4tero_puf_top.bit`.
   - **Option B (Full IEEE Fig. 7 MicroBlaze SoC):** Custom AXI4-Lite slave IP (`c4tero_puf_axi.v`), MicroBlaze C driver (`microblaze_app.c`), and complete Vivado IP Integrator Block Design (`c4tero_mb_soc.bd`).

---

## 2. Directory Structure

```
c4tero-puf-fpga-basys3/
├── rtl/
│   ├── c4tero_cell.v          # Core C4TERO cell (cascaded CARRY4s, LUT6_2/LUT3, isolated readout)
│   ├── c4tero_array.v         # 64-cell array + demux + mux + 128x3 distributed RAM
│   ├── c4tero_puf_axi.v       # AXI4-Lite slave IP peripheral matching IEEE Fig. 7
│   ├── tmv11.v                # Temporal Majority Voting (11 samples) module
│   ├── uart_tx.v              # 115200 baud UART transmitter
│   ├── uart_rx.v              # 115200 baud UART receiver
│   ├── puf_controller.v       # Hardware measurement orchestrator & timers (6ms, 0.1ms, 1us)
│   ├── seg7_display.v         # 4-digit 7-segment display driver (Step 6 toggle counter)
│   └── c4tero_puf_top.v       # Top-level module for Digilent Basys-3
├── constrs/
│   ├── basys3_master.xdc      # Physical pinout, timing, combinatorial loop & pin-locking constraints
│   ├── anchor_cells.tcl       # Anchor placement script for 64 cells across SLICE_X0..X15 Y20..Y35
│   └── c4tero_p&r.tcl         # 5-stage deterministic routing sequence from the paper
├── sim/
│   ├── tb_c4tero_cell.v       # Unit testbench for C4TERO cell (all 8 configurations)
│   ├── tb_c4tero_array.v      # Testbench for 64-cell array & distributed RAM
│   └── tb_puf_top.v           # End-to-end system testbench with virtual UART host
├── sw/
│   ├── calibration.py         # Alpha & Beta matrices, optimal configuration selection algorithm
│   ├── metrics.py             # Cryptographic metrics: Uniqueness, Reliability, BER, UBR, Entropy, ACF
│   ├── uart_interface.py      # Host Python client to run tests and campaign over USB-UART on real board
│   ├── run_simulation.py      # Pre-silicon Monte Carlo stochastic model & verification pipeline
│   └── microblaze_app.c       # MicroBlaze C firmware driver for AXI4-Lite testbed (Fig. 7)
├── scripts/
│   ├── build.tcl              # Automated Vivado build script (Synthesis -> Routing -> Bitstream)
│   ├── create_xpr_project.tcl # Script to regenerate Vivado RTL project
│   ├── create_microblaze_bd.tcl # Script to regenerate Vivado MicroBlaze SoC block design
│   ├── export_schematics.tcl  # Script to export high-res vector PDF schematics
│   ├── measure_loop_delays.tcl# Script to query L1 vs L2 net delays
│   └── test_synth.tcl         # Fast out-of-context synthesis test script
├── reports/
│   ├── utilization.rpt        # Post-route resource utilization report (883 LUTs total, 4.25%)
│   ├── carry4_utilization.rpt # Carry-chain primitive utilization report (exactly 256 CARRY4)
│   ├── timing_summary.rpt     # Static timing analysis report
│   ├── power.rpt              # Power consumption report
│   ├── c4tero_top_schematic.pdf  # Top-level synthesized schematic
│   └── c4tero_cell_schematic.pdf # C4TERO cell schematic
├── block_design/              # MicroBlaze SoC block design (.bd); regenerate the full project with scripts/create_microblaze_bd.tcl
├── project_results_images/    # Board and analysis result images
├── open_vivado_gui.bat        # Double-click to open RTL project in Vivado GUI
├── open_microblaze_gui.bat    # Double-click to open MicroBlaze SoC in Vivado GUI
└── c4tero_puf_top.bit         # Ready-to-program FPGA bitstream
```

---

## 3. Quick Start Guide for Teammates

### A. Program the FPGA Bitstream (Basys-3)
1. Connect your Digilent Basys-3 board via USB.
2. Open Vivado Hardware Manager or run from terminal:
   ```bash
   vivado -mode batch -source scripts/program_board.tcl
   ```
   Or inside Vivado GUI Hardware Manager, select device `xc7a35t_0` and program `c4tero_puf_top.bit`.

### B. Live Hardware Demonstration (Step 6 of Plan)
1. Set `sw[5:0]` to select cell index (e.g. `000000` for Cell 0).
2. Set `sw[9:7]` to select configuration `Conf[2:0]` (e.g. `000` to `111`).
3. Turn `sw[10]` ON to enable manual override mode.
4. Press `btnU` (Up button).
5. The **7-segment display** will immediately show the count of `1`s across 100 transient evaluations:
   - A count between 1 and 99 proves physical metastability and absence of stuck-at faults.
   - Changing `Conf[2:0]` shows different toggle counts, demonstrating working reconfigurability!

### C. Run Data Acquisition from Hardware via USB-UART
Run the Python interface over the Basys-3 USB-UART COM port:
```bash
python sw/uart_interface.py --port COM3
```

### D. Run Synthetic Verification Suite (Pre-Silicon Monte Carlo Model)
```bash
python sw/run_simulation.py
```

### E. Open Projects in Vivado GUI
- To open the **RTL Top project**: Double-click `open_vivado_gui.bat`.
- To open the **MicroBlaze SoC project**: Double-click `open_microblaze_gui.bat`.

---

## 4. Resource Utilization Summary
- **Slice LUTs:** 883 / 20,800 (4.25%)
- **PUF Core + Conf RAM:** 524 LUTs (matches paper's 535 LUTs target)
- **CARRY4 Primitives:** Exactly 256 (64 cells $\times$ 4 carry chains per cell)
- **Slice Registers:** 231 / 41,600 (0.56%)
- **Block RAM:** 0 (using pure distributed RAM in 6 LUTs)


---

> Generated Vivado projects (`mb_soc_proj/`, `c4tero_puf_gui/`) and the reference paper PDF are not committed. Recreate the projects with `scripts/create_xpr_project.tcl` and `scripts/create_microblaze_bd.tcl`.
