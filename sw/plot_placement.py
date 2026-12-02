#!/usr/bin/env python3
"""
Draws where the 64 C4TERO cells sit on the XC7A35T (no GUI needed).
Input: CSV(s) from scripts/export_placement.tcl. One image per CSV, plus a
zoom of cell 5 showing its up and down branch slices.
Usage:
    python sw/plot_placement.py reports/placement.csv reports/placement_auto.csv --out results/placement
"""

import argparse
import csv
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


def load(path):
    rows = list(csv.DictReader(open(path)))
    for r in rows:
        r["cell"], r["x"], r["y"] = int(r["cell"]), int(r["x"]), int(r["y"])
    return rows


def draw(rows, title, path):
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(13, 6), gridspec_kw={"width_ratios": [3, 1]})
    for r in rows:
        c = "#1f5fbf" if "up" in r["block"] else "#c2541b"
        a1.add_patch(plt.Rectangle((r["x"] - 0.4, r["y"] - 0.4), 0.8, 0.8, color=c))
    a1.set_xlim(-1, 66); a1.set_ylim(-1, 150)
    a1.set_xlabel("SLICE X"); a1.set_ylabel("SLICE Y")
    a1.set_title("all 64 cells (blue = up branch CARRY4, orange = down branch CARRY4)", fontsize=9)
    a1.grid(alpha=0.2)
    # zoom on cell 5
    c5 = [r for r in rows if r["cell"] == 5]
    xs = [r["x"] for r in c5]; ys = [r["y"] for r in c5]
    for r in c5:
        c = "#1f5fbf" if "up" in r["block"] else "#c2541b"
        a2.add_patch(plt.Rectangle((r["x"] - 0.4, r["y"] - 0.4), 0.8, 0.8, color=c))
        a2.text(r["x"], r["y"], r["block"].replace("CC_", ""), ha="center", va="center", fontsize=8, color="white")
    a2.set_xlim(min(xs) - 3, max(xs) + 3); a2.set_ylim(min(ys) - 3, max(ys) + 3)
    a2.set_title("cell 5: its four CARRY4 blocks", fontsize=9)
    a2.set_xlabel("SLICE X"); a2.grid(alpha=0.3)
    fig.suptitle(title, fontsize=11)
    fig.tight_layout()
    fig.savefig(path, dpi=120)
    plt.close(fig)
    print("saved", path)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("csv", nargs="+")
    ap.add_argument("--out", default="results/placement")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    for p in args.csv:
        name = os.path.splitext(os.path.basename(p))[0]
        label = "AUTOMATIC placement (Vivado)" if "auto" in name else "MANUAL floorplan (mirrored hard macro)"
        draw(load(p), f"C4TERO cell placement on XC7A35T: {label}", os.path.join(args.out, name + ".png"))


if __name__ == "__main__":
    main()
