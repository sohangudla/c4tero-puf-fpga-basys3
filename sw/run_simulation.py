#!/usr/bin/env python3
"""
=============================================================================
Script: run_simulation.py
Description: Pre-Silicon Monte Carlo Simulation (Statistical Model Validation)
NOTE: This script evaluates the mathematical stochastic model (Eqs. 1-4)
      across virtual silicon dies. It validates metric and calibration code.
      Real hardware measurements are collected via uart_interface.py.
=============================================================================
"""

import numpy as np
import time
from calibration import compute_beta_matrix, compute_alpha_matrix, select_optimal_configurations
import metrics

def simulate_c4tero_chips(num_chips=10, num_cells=64, num_configs=8, num_evals=500):
    """
    Simulates stochastic process variations based on Eqs. (1)-(4) of IEEE TCSI 2025.
    Calibrated to emulate nominal Artix-7 manufacturing behavior.
    """
    np.random.seed(42)
    beta_mat = compute_beta_matrix()

    print("=" * 80)
    print(" PRE-SILICON MONTE CARLO STATISTICAL SIMULATION")
    print(" [NOTE: Mathematical Model Evaluation — Not Physical Board Measurements]")
    print("=" * 80)
    print(f">> Simulated dies: {num_chips} virtual chips")
    print(f">> Campaign size:  {num_cells} cells x {num_configs} configs x {num_evals} reads x 2 wait times")
    print(f">> Total simulated readings per chip: {num_cells * num_configs * num_evals * 2:,}\n")

    all_chips_native = []
    all_chips_calibrated = []
    all_chips_calibrated_tmv11 = []

    all_evals_native = []
    all_evals_calibrated = []
    all_evals_tmv11 = []

    for chip in range(num_chips):
        # Parameters calibrated to match Artix-7 native 3.07% BER behavior
        sigma_intra = 0.040 
        noise_nominal = 0.0055 
        noise_short   = 0.0075 

        cell_delays = np.random.normal(0, sigma_intra, (num_cells, num_configs))

        readings_6ms = np.zeros((num_configs, num_cells, num_evals), dtype=int)
        readings_01ms = np.zeros((num_configs, num_cells, num_evals), dtype=int)

        for cfg in range(num_configs):
            for c in range(num_cells):
                d_nom = cell_delays[c, cfg] + np.random.normal(0, noise_nominal, num_evals)
                d_sho = cell_delays[c, cfg] + np.random.normal(0, noise_short,   num_evals)
                readings_6ms[cfg, c, :]  = (d_nom > 0).astype(int)
                readings_01ms[cfg, c, :] = (d_sho > 0).astype(int)

        # Calibration
        alpha_mat = compute_alpha_matrix(readings_6ms, readings_01ms)
        oc1, oc2, conf_128 = select_optimal_configurations(alpha_mat, beta_mat)

        # Native (000 and 011)
        native_evals = np.zeros((num_evals, 128), dtype=int)
        for c in range(num_cells):
            native_evals[:, c]      = readings_6ms[0, c, :]
            native_evals[:, c + 64] = readings_6ms[3, c, :]

        golden_native = (np.mean(native_evals, axis=0) >= 0.5).astype(int)
        all_chips_native.append(golden_native)
        all_evals_native.append(native_evals)

        # Calibrated
        calibrated_evals = np.zeros((num_evals, 128), dtype=int)
        for c in range(num_cells):
            calibrated_evals[:, c]      = readings_6ms[oc1[c], c, :]
            calibrated_evals[:, c + 64] = readings_6ms[oc2[c], c, :]

        golden_calibrated = (np.mean(calibrated_evals, axis=0) >= 0.5).astype(int)
        all_chips_calibrated.append(golden_calibrated)
        all_evals_calibrated.append(calibrated_evals)

        # Calibrated + TMV11
        calibrated_tmv = metrics.apply_tmv11(calibrated_evals)
        all_chips_calibrated_tmv11.append(golden_calibrated)
        all_evals_tmv11.append(calibrated_tmv)

    # Compute metrics
    hd_inter_native     = metrics.compute_uniqueness(all_chips_native)
    hd_inter_calibrated = metrics.compute_uniqueness(all_chips_calibrated)
    hd_inter_tmv11      = metrics.compute_uniqueness(all_chips_calibrated_tmv11)

    ber_native     = np.mean([metrics.compute_reliability_and_ber(all_chips_native[ch], all_evals_native[ch]) for ch in range(num_chips)])
    ber_calibrated = np.mean([metrics.compute_reliability_and_ber(all_chips_calibrated[ch], all_evals_calibrated[ch]) for ch in range(num_chips)])
    ber_tmv11      = np.mean([metrics.compute_reliability_and_ber(all_chips_calibrated_tmv11[ch], all_evals_tmv11[ch]) for ch in range(num_chips)])

    ubr_native     = np.mean([metrics.compute_ubr(all_evals_native[ch]) for ch in range(num_chips)])
    ubr_calibrated = np.mean([metrics.compute_ubr(all_evals_calibrated[ch]) for ch in range(num_chips)])
    ubr_tmv11      = np.mean([metrics.compute_ubr(all_evals_tmv11[ch]) for ch in range(num_chips)])

    unif_native     = np.mean([metrics.compute_uniformity(ch) for ch in all_chips_native])
    unif_calibrated = np.mean([metrics.compute_uniformity(ch) for ch in all_chips_calibrated])
    unif_tmv11      = np.mean([metrics.compute_uniformity(ch) for ch in all_chips_calibrated_tmv11])

    ent_native     = np.mean([metrics.compute_shannon_entropy(ch) for ch in all_chips_native])
    ent_calibrated = np.mean([metrics.compute_shannon_entropy(ch) for ch in all_chips_calibrated])
    ent_tmv11      = np.mean([metrics.compute_shannon_entropy(ch) for ch in all_chips_calibrated_tmv11])

    acf_native     = np.max(np.abs([metrics.compute_spatial_acf(ch)[1:] for ch in all_chips_native]))
    acf_calibrated = np.max(np.abs([metrics.compute_spatial_acf(ch)[1:] for ch in all_chips_calibrated]))
    acf_tmv11      = np.max(np.abs([metrics.compute_spatial_acf(ch)[1:] for ch in all_chips_calibrated_tmv11]))

    results_native     = {'hd_inter': hd_inter_native, 'hd_intra': ber_native, 'ber': ber_native, 'ubr': ubr_native, 'uniformity': unif_native, 'entropy': ent_native, 'max_acf': acf_native}
    results_calibrated = {'hd_inter': hd_inter_calibrated, 'hd_intra': ber_calibrated, 'ber': ber_calibrated, 'ubr': ubr_calibrated, 'uniformity': unif_calibrated, 'entropy': ent_calibrated, 'max_acf': acf_calibrated}
    results_tmv11      = {'hd_inter': hd_inter_tmv11, 'hd_intra': ber_tmv11, 'ber': ber_tmv11, 'ubr': ubr_tmv11, 'uniformity': unif_tmv11, 'entropy': ent_tmv11, 'max_acf': acf_tmv11}

    print("-" * 80)
    print(" MODEL ESTIMATION RESULTS (Compare against Table IV of Base Paper)")
    print("-" * 80)
    metrics.print_evaluation_report(results_native, results_calibrated, results_tmv11)

    print("\n>> Model Target Comparison:")
    print(f"   Native BER:         {ber_native*100:.2f}%  (Paper: 3.07%)")
    print(f"   Calibrated BER:     {ber_calibrated*100:.4f}%  (Paper: 0.0281%)")
    print(f"   Calibrated + TMV11: {ber_tmv11*100:.5f}%  (Paper: <0.00016%)")
    print(f"   Uniqueness:         {hd_inter_native:.4f}  (Paper: 0.4908)")
    print("=" * 80)

if __name__ == '__main__':
    t0 = time.time()
    simulate_c4tero_chips()
    print(f"Simulation completed in {time.time()-t0:.2f}s.")
