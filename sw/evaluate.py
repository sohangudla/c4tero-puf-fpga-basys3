#!/usr/bin/env python3
"""
Computes the PUF metrics from measured board data (results/<board>/ written by
sw/campaign.py) for three settings: native, calibrated, calibrated + TMV11.
Writes results/evaluation.md and results/evaluation.csv.

Usage: python sw/evaluate.py results/board1 results/board2 results/board3
Only measured data is used. Uniqueness needs at least two boards.
"""

import argparse
import csv
import json
import os

import numpy as np
from statistics import NormalDist

import metrics

def load_keys(path):
    with open(path) as fp:
        rows = list(csv.reader(fp))[1:]
    return np.array([[int(v) for v in r] for r in rows], dtype=int)


def skew_model(uniformity, skew_ps):
    """Process-variation sigma implied by a measured uniformity (bit = sign(s + X),
    X ~ N(0, sigma), so uniformity = Phi(s/sigma)), and the inter-chip HD that
    this model predicts, 2p(1-p). Returns (sigma_ps or None, predicted_hd)."""
    p = min(max(uniformity, 1e-6), 1 - 1e-6)
    z = abs(NormalDist().inv_cdf(p))
    sigma = skew_ps / z if z > 0.01 else None      # p ~ 0.5: sigma >> skew
    return sigma, 2 * p * (1 - p)


def mean_skew(path):
    """Mean post-route branch skew (ps) over all cells of a loop_delays CSV, or None."""
    if not os.path.exists(path):
        return None
    return float(np.mean([float(r["skew"]) for r in csv.DictReader(open(path))]))


def _label(cells):
    cells = sorted(cells)
    return f"{cells[0]}-{cells[-1]}" if cells == list(range(cells[0], cells[-1] + 1)) else f"{len(cells)} cells"


def skew_groups(path, max_groups=6, n_bins=4):
    """Cells grouped by their post-route branch skew (a loop_delays CSV).
    Manual floorplan: a few exact skew values, one group each. Automatic placement: every
    cell has its own skew, so the cells are split into n_bins equal-size bins by skew
    (otherwise each group would hold one cell and nothing could be resolved).
    Returns [(skew_ps, [cell, ...], label), ...] sorted by skew; skew_ps is the bin mean."""
    if not os.path.exists(path):
        return []
    rows = [(float(r["skew"]), int(r["cell"])) for r in csv.DictReader(open(path))]
    g = {}
    for sk, c in rows:
        g.setdefault(round(sk), []).append(c)
    if len(g) <= max_groups:
        return [(sk, cells, _label(cells)) for sk, cells in sorted(g.items())]
    rows.sort()
    out = []
    for b in range(n_bins):
        part = rows[b * len(rows) // n_bins:(b + 1) * len(rows) // n_bins]
        lo, hi = part[0][0], part[-1][0]
        out.append((round(float(np.mean([r[0] for r in part]))), [r[1] for r in part],
                    f"{len(part)} cells, {lo:.0f}-{hi:.0f} ps"))
    return out


def group_analysis(boards_evals, groups, sigma_assumed=20.0):
    """Per skew group: uniformity, inter-chip HD, implied sigma, and the model
    prediction at an assumed sigma. Key bit k belongs to cell k % 64."""
    goldens = [metrics.golden_key(e) for e in boards_evals]
    out = []
    for skew, cells, label in groups:
        bits = [k for k in range(128) if k % 64 in cells]
        p = float(np.mean([np.mean(g[bits]) for g in goldens]))
        hd = metrics.uniqueness([g[bits] for g in goldens]) if len(goldens) > 1 else float("nan")
        sigma, hd_from_p = skew_model(p, skew)
        p_pred = NormalDist().cdf(skew / sigma_assumed)
        out.append({"skew_ps": skew, "cells": label, "n_cells": len(cells),
                    "n_obs": len(bits) * len(goldens), "uniformity": p, "bias": abs(p - 0.5),
                    "std_err": float(np.sqrt(max(p * (1 - p), 1e-6) / (len(bits) * len(goldens)))),
                    "sigma_ps": sigma, "hd_measured": hd, "hd_from_p": hd_from_p,
                    "p_pred": p_pred, "hd_pred": 2 * p_pred * (1 - p_pred)})
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("boards", nargs="+")
    ap.add_argument("--skew-ps", type=float, default=None,
                    help="systematic branch skew in ps; default: mean skew of the --delays file")
    ap.add_argument("--delays", default="reports/loop_delays.csv",
                    help="per-cell STA delays of the bitstream that was measured (for the skew groups)")
    ap.add_argument("--sigma-assumed", type=float, default=20.0, help="model sigma for the prediction column")
    args = ap.parse_args()
    os.makedirs("results", exist_ok=True)
    skew_src = "given with --skew-ps"
    if args.skew_ps is None:
        args.skew_ps = mean_skew(args.delays)
        skew_src = f"mean of {args.delays}"
        if args.skew_ps is None:
            raise SystemExit(f"no delays file {args.delays}: pass --delays or --skew-ps")
    if any(b.rstrip("/\\").endswith("_auto") for b in args.boards) and "auto" not in args.delays:
        print(f"WARNING: boards look like automatic-placement runs but --delays is {args.delays}; "
              "use --delays reports/loop_delays_auto.csv")

    sets = {"native": "keys_native.csv", "calibrated": "keys_cal.csv", "calibrated + TMV11": "keys_tmv.csv"}
    res = {}
    for name, fname in sets.items():
        data = [load_keys(os.path.join(b, fname)) for b in args.boards if os.path.exists(os.path.join(b, fname))]
        if data:
            res[name] = metrics.summarise(data)
            res[name]["evals"] = int(np.mean([len(d) for d in data]))

    lines = ["# C4TERO measured results", "",
             f"Boards: {', '.join(os.path.basename(b) for b in args.boards)} (Basys-3, XC7A35T, room temperature).",
             "Reference key of each board = bitwise majority of its evaluations; BER = mean HD to it.", "",
             "| Metric | " + " | ".join(res) + " | Paper (native, 10 x XC7A100T) |",
             "|---|" + "---|" * (len(res) + 1)]
    rows = [("BER (intra-HD)", "ber", "{:.3%}", "3.07 %"),
            ("Unstable bit ratio", "ubr", "{:.2%}", "18.91 %"),
            ("Uniqueness (inter-HD)", "uniqueness", "{:.4f}", "0.4908"),
            ("Uniformity", "uniformity", "{:.4f}", "0.4770"),
            ("Shannon entropy", "entropy", "{:.4f}", "0.9985"),
            ("Lags outside 95 % ACF bound", "acf_outside", "{:.1%}", "within +-0.0472"),
            ("Evaluations per board", "evals", "{}", "500")]
    for label, k, fmt, paper in rows:
        vals = []
        for r in res.values():
            v = r.get(k)
            vals.append("n/a" if v is None or (isinstance(v, float) and np.isnan(v)) else fmt.format(v))
        lines.append(f"| {label} | " + " | ".join(vals) + f" | {paper} |")

    if "native" in res:
        u = res["native"]["uniformity"]
        sigma, hd_pred = skew_model(u, args.skew_ps)
        lines += ["", "## Is the systematic skew small enough? (native data)", "",
                  "Model: bit = sign(s + X), X ~ N(0, sigma); uniformity = Phi(s/sigma), inter-chip HD = 2p(1-p).",
                  f"- STA skew s = {args.skew_ps:.1f} ps ({skew_src}), measured uniformity p = {u:.4f}",
                  f"- implied process variation sigma = " + (f"{sigma:.1f} ps" if sigma else "much larger than s (p ~ 0.5)"),
                  f"- inter-chip HD predicted from p: {hd_pred:.3f}; measured: "
                  + ("n/a (one board)" if np.isnan(res['native']['uniqueness']) else f"{res['native']['uniqueness']:.3f}"),
                  "- pass criterion is the measured inter-chip HD close to 0.5, not uniformity.",
                  "- predicted and measured HD agreeing supports the model; a large gap means another effect dominates."]

    groups = skew_groups(args.delays)
    native = [load_keys(os.path.join(b, "keys_native.csv")) for b in args.boards
              if os.path.exists(os.path.join(b, "keys_native.csv"))]
    ga = group_analysis(native, groups, args.sigma_assumed) if (groups and native) else []
    if ga:
        lines += ["", "## Skew groups: cells grouped by known post-route skew (native data)", "",
                  f"Cells are grouped by their post-route branch skew ({args.delays}). The model predicts the bias "
                  f"|uniformity - 0.5| to grow with skew; each group gives its own sigma estimate.", "",
                  f"| skew (ps) | cells | observations | uniformity (+-1 s.e.) | predicted at sigma={args.sigma_assumed:g} ps "
                  "| implied sigma (ps) | inter-chip HD | HD from uniformity | predicted HD |",
                  "|---|---|---|---|---|---|---|---|---|"]
        for g in ga:
            sg = f"{g['sigma_ps']:.1f}" if g["sigma_ps"] else "much larger than s"
            hdm = "n/a (one board)" if np.isnan(g["hd_measured"]) else f"{g['hd_measured']:.3f}"
            lines.append(f"| {g['skew_ps']} | {g['cells']} | {g['n_obs']} | {g['uniformity']:.3f} +- {g['std_err']:.3f} | {g['p_pred']:.3f} "
                         f"| {sg} | {hdm} | {g['hd_from_p']:.3f} | {g['hd_pred']:.3f} |")
        lo, rest = ga[0], ga[1:]
        gap = min(g["bias"] for g in rest) - lo["bias"]
        se = max(np.hypot(lo["std_err"], g["std_err"]) for g in rest)
        verdict = ("yes" if gap > 2 * se else "not resolved" if gap > -2 * se else "no")
        lines += ["", f"- decisive test: is the {lo['skew_ps']} ps group clearly less biased than the others? "
                  f"**{verdict}** (gap {gap:+.3f}, 2 s.e. = {2 * se:.3f}). yes: branch skew drives the bias; "
                  "no: something else dominates. Groups whose predicted uniformities differ by less than about "
                  "2 s.e. (here the higher-skew groups) cannot be ordered with this many boards.",
                  "- the implied sigma values of the groups agreeing supports the model; disagreement is itself a finding."]
        with open(os.path.join("results", "evaluation_groups.csv"), "w", newline="") as fp:
            w = csv.DictWriter(fp, fieldnames=list(ga[0].keys())); w.writeheader(); w.writerows(ga)

    for b in args.boards:
        mp = os.path.join(b, "meta.json")
        if os.path.exists(mp):
            m = json.load(open(mp))
            env = m.get("environment", [])
            temps = ", ".join(f"{e['temp_c']} degC" for e in env)
            lines.append("")
            lines.append(f"- {m['board']}: stable OC(i) {m.get('stable_oc1', '?')}/64, "
                         f"stable OC(i+64) {m.get('stable_oc2', '?')}/64; die temperature: {temps}")

    open("results/evaluation.md", "w").write("\n".join(lines) + "\n")
    with open("results/evaluation.csv", "w", newline="") as fp:
        w = csv.writer(fp)
        w.writerow(["setting"] + [r[1] for r in rows])
        for name, r in res.items():
            w.writerow([name] + [r.get(x[1]) for x in rows])
    print("\n".join(lines))
    print("\nsaved results/evaluation.md and results/evaluation.csv")


if __name__ == "__main__":
    main()
