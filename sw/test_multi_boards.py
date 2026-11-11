#!/usr/bin/env python3
"""
=============================================================================
Script: test_multi_boards.py
Description: Automated Multi-FPGA Acquisition & Metrics Evaluator
Reference: "C4TERO PUF", IEEE TCSI 2025 (Equations 5 & 6)
Usage:
    Connect Basys-3 boards one by one (or on multiple COM ports).
    Acquires real physical silicon responses, extracts 128-bit PUF keys,
    computes physical Uniqueness (HD_inter), Reliability (HD_intra), and BER!
=============================================================================
"""

import os
import sys
import time
import numpy as np
from uart_interface import C4TEROUartClient

def acquire_chip_data(port, chip_id, num_evals=50):
    """Acquires repeated 128-bit evaluations from a physical Basys-3 board."""
    client = C4TEROUartClient(port=port, baudrate=115200, timeout=2.0)
    if not client.connect():
        print(f"[ERROR] Could not connect to {port}")
        return None

    print(f"\n>> Acquiring {num_evals} repeated 128-bit keys from Chip #{chip_id} on {port}...")
    chip_evals = np.zeros((num_evals, 128), dtype=int)

    try:
        for ev in range(num_evals):
            sys.stdout.write(f"\r   Progress: Evaluation {ev+1}/{num_evals}")
            sys.stdout.flush()
            for bit_pos in range(128):
                cell_idx = bit_pos % 64
                bit_idx  = bit_pos // 64
                bit_val = client.read_puf_bit(cell_idx, bit_idx)
                chip_evals[ev, bit_pos] = bit_val
        print("\n   [SUCCESS] Acquisition complete for this chip.")
    finally:
        client.close()

    return chip_evals

def compute_hardware_metrics(chips_data):
    """
    Computes exact physical metrics based on Equations (5) and (6) of IEEE TCSI 2025.
    chips_data: list of 2D numpy arrays [num_evals, 128]
    """
    num_chips = len(chips_data)
    num_evals, num_bits = chips_data[0].shape

    print("\n" + "=" * 70)
    print(" REAL HARDWARE PHYSICAL SILICON METRICS EVALUATION")
    print("=" * 70)
    print(f">> Total Physical Boards Tested: {num_chips}")
    print(f">> Key Length per Board:         {num_bits} bits")
    print(f">> Repeated Evaluations:         {num_evals} reads/board\n")

    # 1. Golden Reference Key per Chip (Majority vote across reads)
    golden_keys = []
    for c in range(num_chips):
        mean_resp = np.mean(chips_data[c], axis=0)
        golden_key = (mean_resp >= 0.5).astype(int)
        golden_keys.append(golden_key)
        hex_key = "".join([f"{int(''.join(map(str, golden_key[i:i+4])), 2):X}" for i in range(0, num_bits, 4)])
        print(f"Chip #{c+1} Golden 128-bit Key: {hex_key}")

    # 2. Inter-PUF Uniqueness (HD_inter, Eq. 5)
    hd_inter_pairs = []
    print("\n>> Pairwise Inter-PUF Hamming Distance (Uniqueness):")
    for i in range(num_chips - 1):
        for j in range(i + 1, num_chips):
            hd = np.sum(golden_keys[i] != golden_keys[j]) / float(num_bits)
            hd_inter_pairs.append(hd)
            print(f"   HD(Chip #{i+1}, Chip #{j+1}) = {hd * 100:.2f}% ({np.sum(golden_keys[i] != golden_keys[j])} / {num_bits} bits)")

    avg_uniqueness = np.mean(hd_inter_pairs) if hd_inter_pairs else 0.5

    # 3. Intra-PUF Reliability & Bit Error Rate (BER, Eq. 6)
    chip_bers = []
    for c in range(num_chips):
        err_count = 0
        for ev in range(num_evals):
            err_count += np.sum(chips_data[c][ev] != golden_keys[c])
        ber = err_count / float(num_evals * num_bits)
        chip_bers.append(ber)
        print(f"   Chip #{c+1} Intra-PUF BER: {ber * 100:.3f}% (Reliability = {(1.0 - ber) * 100:.3f}%)")

    avg_ber = np.mean(chip_bers)

    # 4. Uniformity
    uniformities = [np.mean(gk) for gk in golden_keys]
    avg_uniformity = np.mean(uniformities)

    print("\n" + "=" * 70)
    print(" SUMMARY HARDWARE REPORT (Compare with IEEE Table IV)")
    print("=" * 70)
    print(f"Physical Uniqueness (HD_inter):  {avg_uniqueness * 100:.2f}%  (Paper: 49.08%, Ideal: 50.00%)")
    print(f"Physical Reliability:           {(1.0 - avg_ber) * 100:.3f}% (Ideal: 100.00%)")
    print(f"Physical Bit Error Rate (BER):   {avg_ber * 100:.3f}%   (Paper Native: 3.07%)")
    print(f"Physical Uniformity:             {avg_uniformity * 100:.2f}%  (Paper: 47.70%, Ideal: 50.00%)")
    print("=" * 70)

    # Save summary report to CSV
    os.makedirs("results", exist_ok=True)
    csv_path = os.path.join("results", "hardware_evaluation_report.csv")
    with open(csv_path, "w") as fp:
        fp.write("Metric,Measured Physical Value,Paper Value,Ideal Value\n")
        fp.write(f"Uniqueness (HD_inter),{avg_uniqueness * 100:.2f}%,49.08%,50.00%\n")
        fp.write(f"Reliability,{(1.0 - avg_ber) * 100:.3f}%,-,100.00%\n")
        fp.write(f"Bit Error Rate (BER),{avg_ber * 100:.3f}%,3.07%,0.00%\n")
        fp.write(f"Uniformity,{avg_uniformity * 100:.2f}%,47.70%,50.00%\n")
    print(f">> Saved hardware report to: {csv_path}")

def main():
    print("====================================================================")
    print(" C4TERO PUF Multi-FPGA Physical Hardware Testing Suite")
    print(" Reference: IEEE TCSI February 2025 (Section IV, Eqs. 5 & 6)")
    print("====================================================================")

    os.makedirs("results", exist_ok=True)
    chips_data = []

    try:
        num_boards = int(input("How many FPGA boards do you have available today (e.g. 3 or 4)? ").strip())
    except Exception:
        num_boards = 3

    for b in range(num_boards):
        print(f"\n--- Board #{b+1} Setup ---")
        port = input(f"Enter COM port for Board #{b+1} (e.g. COM3, COM4): ").strip()
        if not port:
            port = f"COM{3+b}"

        input(f"Connect Board #{b+1}, make sure bitstream is programmed, and press [Enter] to start reading...")
        data = acquire_chip_data(port, chip_id=b+1, num_evals=50)
        if data is not None:
            chips_data.append(data)
            np.save(f"results/chip_{b+1}_raw_evals.npy", data)
            print(f">> Saved raw evaluations to: results/chip_{b+1}_raw_evals.npy")

    if len(chips_data) >= 2:
        compute_hardware_metrics(chips_data)
    else:
        print("[WARN] Need at least 2 boards to compute Inter-PUF Uniqueness.")

if __name__ == '__main__':
    main()
