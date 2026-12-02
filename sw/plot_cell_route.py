#!/usr/bin/env python3
"""
Draws one C4TERO cell (its four CARRY4 tiles) and the tiles crossed by its
routed L1, L2 and en nets, for the manual and the automatic build side by side.
Usage: python sw/plot_cell_route.py reports/cell5_route.csv reports/cell5_route_auto.csv --out results/placement/cell5_routing.png
"""

import argparse
import csv

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

COL = {"L1": "#d62728", "L2": "#2ca02c", "en_up": "#1f5fbf", "en_down": "#c2541b"}


def draw(ax, path, title):
    rows = list(csv.DictReader(open(path)))
    xs = [int(r["x"]) for r in rows]; ys = [int(r["y"]) for r in rows]
    off = {"L1": (-0.2, -0.2), "L2": (0.2, 0.2), "en_up": (-0.2, 0.2), "en_down": (0.2, -0.2)}
    for name, c in COL.items():
        pts = [(int(r["x"]) + off[name][0], int(r["y"]) + off[name][1]) for r in rows if r["kind"] == "net" and r["name"] == name]
        if pts:
            ax.scatter(*zip(*pts), s=40, color=c, label=f"{name} net ({len(pts)} tiles)", zorder=3)
    for r in rows:
        if r["kind"] == "block":
            c = "#1f5fbf" if "up" in r["name"] else "#c2541b"
            ax.add_patch(plt.Rectangle((int(r["x"]) - 0.45, int(r["y"]) - 0.45), 0.9, 0.9, fill=False, ec=c, lw=2.5, zorder=4))
            ax.text(int(r["x"]), int(r["y"]) + 0.6, r["name"].replace("CC_", ""), ha="center", fontsize=8, color=c)
    ax.set_xlim(min(xs) - 2, max(xs) + 2); ax.set_ylim(max(ys) + 2, min(ys) - 2)   # device rows grow downwards
    ax.set_aspect("equal"); ax.grid(alpha=0.3)
    ax.set_xlabel("tile column"); ax.set_ylabel("tile row")
    ax.set_title(title, fontsize=10); ax.legend(fontsize=7, loc="upper right")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("manual"); ap.add_argument("auto")
    ap.add_argument("--out", default="results/placement/cell5_routing.png")
    a = ap.parse_args()
    fig, (l, r) = plt.subplots(1, 2, figsize=(13, 6))
    draw(l, a.manual, "Manual mirrored floorplan (this work)")
    draw(r, a.auto, "Automatic placement (Vivado)")
    fig.suptitle("Cell 5: CARRY4 tiles (boxes) and tiles crossed by its routed loop and enable nets", fontsize=11)
    fig.tight_layout(); fig.savefig(a.out, dpi=130)
    print("saved", a.out)


if __name__ == "__main__":
    main()
