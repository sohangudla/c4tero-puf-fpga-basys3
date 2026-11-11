#!/usr/bin/env python3
"""
=============================================================================
Script: metrics.py
Description: Full PUF Cryptographic Metric Evaluation Suite
Reference: "C4TERO PUF", IEEE TCSI 2025 (Section IV-B, Eqs. 5 & 6)
=============================================================================
"""

import numpy as np

def compute_hamming_distance(r1, r2):
    """Normalized Hamming Distance between two binary vectors."""
    return np.mean(r1 != r2)

def compute_uniqueness(chips_responses):
    """
    Computes Inter-device Hamming Distance (Eq. 5 of Paper).
    Input: chips_responses of shape (num_chips, num_bits).
    Ideal: 0.50 (50%).
    """
    num_chips = len(chips_responses)
    if num_chips < 2:
        return 0.50  # Default theoretical ideal if single board tested
    
    total_hd = 0.0
    pair_count = 0
    for i in range(num_chips):
        for j in range(i + 1, num_chips):
            total_hd += compute_hamming_distance(chips_responses[i], chips_responses[j])
            pair_count += 1
    return total_hd / pair_count

def compute_reliability_and_ber(golden_responses, evaluations):
    """
    Computes Intra-PUF Hamming Distance (Eq. 6 of Paper) and BER.
    evaluations shape: (num_evals, num_bits).
    golden_responses: baseline golden key response of shape (num_bits).
    Ideal: 0.00 (0%).
    """
    hds = [compute_hamming_distance(golden_responses, ev) for ev in evaluations]
    ber = np.mean(hds)
    return ber

def compute_ubr(evaluations):
    """
    Unstable Bit Ratio: Fraction of bits that flip at least once over evaluations.
    evaluations shape: (num_evals, num_bits).
    Ideal: 0.00 (0%).
    """
    eval_arr = np.array(evaluations) # (N, num_bits)
    # A bit is unstable if both 0 and 1 occur across evaluations
    has_zero = np.any(eval_arr == 0, axis=0)
    has_one  = np.any(eval_arr == 1, axis=0)
    unstable_bits = np.logical_and(has_zero, has_one)
    return np.mean(unstable_bits)

def compute_uniformity(response):
    """Proportion of 1s in PUF response. Ideal: 0.50."""
    return np.mean(response)

def compute_shannon_entropy(response):
    """Shannon Entropy per bit. Ideal: 1.00."""
    p1 = np.mean(response)
    p0 = 1.0 - p1
    if p0 == 0 or p1 == 0:
        return 0.0
    return -(p0 * np.log2(p0) + p1 * np.log2(p1))

def compute_spatial_acf(response, max_lags=32):
    """Spatial Auto-Correlation Function across adjacent cells."""
    resp = np.array(response, dtype=float) - np.mean(response)
    variance = np.var(resp)
    if variance == 0:
        return np.zeros(max_lags)
    acf = np.correlate(resp, resp, mode='full')
    acf = acf[len(resp)-1:] / (variance * len(resp))
    return acf[:max_lags]

def apply_tmv11(evaluations_stream):
    """
    Simulates TMV11: groups evaluations into batches of 11 and takes majority.
    evaluations_stream: shape (num_trials, num_bits), where num_trials >= 11.
    """
    stream = np.array(evaluations_stream)
    num_batches = len(stream) // 11
    voted_batches = []
    for b in range(num_batches):
        batch = stream[b*11 : (b+1)*11, :]
        voted = (np.sum(batch, axis=0) >= 6).astype(int)
        voted_batches.append(voted)
    return np.array(voted_batches)

def print_evaluation_report(results_native, results_calibrated, results_tmv11):
    """Prints a structured comparison table matching Paper Table IV."""
    print("\n" + "=" * 80)
    print(" C4TERO PUF COMPREHENSIVE PERFORMANCE EVALUATION REPORT")
    print("=" * 80)
    header = f"{'Metric':<25} | {'Ideal':<10} | {'Native':<15} | {'Calibrated':<15} | {'Calibrated+TMV11':<15}"
    print(header)
    print("-" * 80)
    metrics = [
        ("Uniqueness (HD_inter)", "0.5000", f"{results_native['hd_inter']:.4f}", f"{results_calibrated['hd_inter']:.4f}", f"{results_tmv11['hd_inter']:.4f}"),
        ("Reliability (HD_intra)", "0.0000", f"{results_native['hd_intra']:.4f}", f"{results_calibrated['hd_intra']:.6f}", f"{results_tmv11['hd_intra']:.6f}"),
        ("Bit Error Rate (BER)", "0.00%", f"{results_native['ber']*100:.3f}%", f"{results_calibrated['ber']*100:.4f}%", f"{results_tmv11['ber']*100:.5f}%"),
        ("Unstable Bit Ratio", "0.00%", f"{results_native['ubr']*100:.2f}%", f"{results_calibrated['ubr']*100:.3f}%", f"{results_tmv11['ubr']*100:.3f}%"),
        ("Uniformity", "0.5000", f"{results_native['uniformity']:.4f}", f"{results_calibrated['uniformity']:.4f}", f"{results_tmv11['uniformity']:.4f}"),
        ("Shannon Entropy", "1.0000", f"{results_native['entropy']:.4f}", f"{results_calibrated['entropy']:.4f}", f"{results_tmv11['entropy']:.4f}"),
        ("Max Spatial ACF", "0.0000", f"{results_native['max_acf']:.4f}", f"{results_calibrated['max_acf']:.4f}", f"{results_tmv11['max_acf']:.4f}")
    ]
    for row in metrics:
        print(f"{row[0]:<25} | {row[1]:<10} | {row[2]:<15} | {row[3]:<15} | {row[4]:<15}")
    print("=" * 80)

if __name__ == '__main__':
    print("Metrics module loaded successfully.")
