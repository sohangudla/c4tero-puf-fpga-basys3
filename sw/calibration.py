#!/usr/bin/env python3
"""
C4TERO calibration (alpha and beta factors, optimal-configuration selection).

Reference: F. Spagnolo et al., IEEE TCSI 72(2), 2025, Sec. III-B and Fig. 6.

* Table II below is transcribed from the paper and matches the LUT INIT values
  in rtl/c4tero_cell.v (checked row by row).
* beta(t, v): XNOR popcount between the 14 multiplexer selectors (MX1..MX7 of
  the up and down branches) of Conf t and Conf v, divided by 14. MX2, MX4 and
  MX6 are always 1, so they always match.
* alpha(j, i): instability of Conf j of cell i = min(#ones, #zeros) / N, worst
  case of the 6 ms and 0.1 ms readings (range 0 .. 0.5).
* Selection follows Fig. 6 exactly as the hardware engine (rtl/calib_engine.v)
  does it, including tie-breaking (lowest index; beta ties by Conf index), so
  host and on-chip calibration choose the same configurations.

Run directly to print the beta matrix and the ascending-beta order, or with
--check-dump sim/run/tb_puf_top/enroll_dump.txt to verify the hardware choices.
"""

import argparse
import csv
import numpy as np

# Table II: Conf -> (S1, S3, S5, S7, D1, D5) per branch (True = "not")
TABLE_II_UP = {
    0: ([0, 0, 1, 1], True,  False),
    1: ([0, 0, 1, 1], True,  False),
    2: ([1, 1, 0, 0], False, True),
    3: ([1, 1, 0, 0], False, True),
    4: ([0, 1, 0, 1], True,  False),
    5: ([0, 0, 1, 0], False, True),
    6: ([0, 1, 1, 0], True,  False),
    7: ([1, 0, 0, 1], False, True),
}
TABLE_II_DOWN = {
    0: ([0, 0, 1, 1], True,  False),
    1: ([1, 1, 0, 0], False, True),
    2: ([0, 0, 1, 1], True,  False),
    3: ([1, 1, 0, 0], False, True),
    4: ([0, 1, 0, 1], True,  False),
    5: ([0, 0, 1, 0], False, True),
    6: ([0, 1, 1, 0], True,  False),
    7: ([1, 0, 0, 1], False, True),
}


def get_14_selectors(conf):
    """Selectors [MX1..MX7] of the up branch followed by those of the down branch."""
    up = TABLE_II_UP[conf][0]
    dn = TABLE_II_DOWN[conf][0]
    return [up[0], 1, up[1], 1, up[2], 1, up[3]] + [dn[0], 1, dn[1], 1, dn[2], 1, dn[3]]


def compute_beta_matrix():
    """8x8 beta matrix (normalised XNOR popcount over 14 selectors)."""
    beta = np.zeros((8, 8))
    for t in range(8):
        for v in range(8):
            beta[t, v] = np.sum(np.array(get_14_selectors(t)) == np.array(get_14_selectors(v))) / 14.0
    return beta


def beta_order(conf, beta=None):
    """Other Confs sorted by ascending beta w.r.t. conf, ties by Conf index (Fig. 6b 'G')."""
    beta = compute_beta_matrix() if beta is None else beta
    return sorted([v for v in range(8) if v != conf], key=lambda v: (beta[conf, v], v))


def alpha_from_counts(ones_long, ones_short, n):
    """alpha = worst case of min(ones, n - ones) / n at the two waiting times."""
    a_l = np.minimum(ones_long, n - ones_long) / n
    a_s = np.minimum(ones_short, n - ones_short) / n
    return np.maximum(a_l, a_s)


def compute_alpha_matrix(readings_6ms, readings_01ms):
    """alpha (8 x 64) from raw readings of shape (8, 64, N) with values 0/1."""
    n = readings_6ms.shape[2]
    return alpha_from_counts(readings_6ms.sum(axis=2), readings_01ms.sum(axis=2), n)


def select_cell(alpha_col, beta=None):
    """Fig. 6 for one cell. alpha_col: 8 alpha values. Returns (OC(i), OC(i+64))."""
    a = list(alpha_col)
    zero = [j for j in range(8) if a[j] == 0]
    oc1 = zero[0] if zero else int(np.argmin(a))           # argmin -> first minimum
    g = beta_order(oc1, beta)
    zero2 = [v for v in g if a[v] == 0]
    if zero2:
        oc2 = zero2[0]
    else:
        oc2 = min(g, key=lambda v: (a[v], g.index(v)))      # first minimum in G order
    return oc1, oc2


def select_optimal_configurations(alpha_matrix, beta_matrix=None):
    """alpha_matrix: 8 x 64. Returns oc_bit1[64], oc_bit2[64], conf_memory[128]."""
    beta = compute_beta_matrix() if beta_matrix is None else beta_matrix
    oc1 = np.zeros(64, dtype=int)
    oc2 = np.zeros(64, dtype=int)
    for i in range(64):
        oc1[i], oc2[i] = select_cell(alpha_matrix[:, i], beta)
    return oc1, oc2, np.concatenate([oc1, oc2])


def load_campaign_csv(path):
    """Read sw/campaign.py output -> (alpha 8x64, n, ones_long 8x64, ones_short 8x64)."""
    ones = {}
    n = None
    with open(path, newline="") as fp:
        for row in csv.DictReader(fp):
            key = (int(row["cell"]), int(row["conf"]), row["wait"])
            ones[key] = int(row["ones"])
            n = int(row["n"])
    ol = np.zeros((8, 64), dtype=int)
    os_ = np.zeros((8, 64), dtype=int)
    for (c, j, w), v in ones.items():
        (ol if w == "6ms" else os_)[j, c] = v
    return alpha_from_counts(ol, os_, n), n, ol, os_


def check_dump(path):
    """Compare the hardware engine's choices (testbench dump) with select_cell()."""
    bad = 0
    rows = 0
    for line in open(path):
        if line.startswith("#") or not line.strip():
            continue
        v = [int(x) for x in line.split()]
        cell, alphas, hw1, hw2 = v[0], v[1:9], v[9], v[10]
        sw1, sw2 = select_cell(alphas)
        rows += 1
        if (sw1, sw2) != (hw1, hw2):
            bad += 1
            print(f"cell {cell}: hardware ({hw1},{hw2}) python ({sw1},{sw2}) alpha={alphas}")
    print(f"checked {rows} cells, {bad} mismatches")
    return bad == 0 and rows == 64


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check-dump", help="enroll_dump.txt written by sim/tb_puf_top.v")
    args = ap.parse_args()
    if args.check_dump:
        raise SystemExit(0 if check_dump(args.check_dump) else 1)
    beta = compute_beta_matrix()
    print("beta matrix (from Table II, not a measurement):")
    for t in range(8):
        print(f"  Conf {t:03b}: " + " ".join(f"{beta[t, v]:.3f}" for v in range(8)))
    print("ascending-beta order G (used by rtl/calib_engine.v):")
    for t in range(8):
        print(f"  {t}: {beta_order(t, beta)}")
    print(f"least correlated with 000: {beta_order(0, beta)[0]:03b} (beta = {beta[0, 3]:.3f})")
