"""Draws the two lab figures from the CSVs in this folder.
Run: python lab_results/make_lab_figures.py  (needs matplotlib)"""
import csv, os, shutil
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
H = os.path.dirname(os.path.abspath(__file__))
G = os.path.join(H, "..", "screenshots", "generated")
rd = lambda f: list(csv.DictReader(open(os.path.join(H, f))))
man = {r["setting"]: r for r in rd("evaluation_manual.csv")}
aut = {r["setting"]: r for r in rd("evaluation_auto.csv")}

# 1: manual vs automatic (native) + calibrated
labels = ["Uniqueness", "Uniformity", "Entropy"]
keys = ["uniqueness", "uniformity", "entropy"]
a = [float(aut["native"][k]) for k in keys]
m = [float(man["native"][k]) for k in keys]
c = [float(man["calibrated"][k]) for k in keys]
fig, ax = plt.subplots(figsize=(6.4, 3.4))
x = range(3); w = 0.26
for off, v, lab, col in ((-w, a, "Automatic placement (existing)", "#c0504d"),
                         (0, m, "Manual floorplan (novelty 1)", "#4f81bd"),
                         (w, c, "Manual + calibration", "#2e7d32")):
    b = ax.bar([i + off for i in x], v, w, label=lab, color=col)
    for r, val in zip(b, v):
        ax.text(r.get_x() + r.get_width() / 2, val + 0.015, f"{val:.3f}", ha="center", fontsize=7)
ax.axhline(0.5, ls="--", lw=0.8, color="k"); ax.text(2.45, 0.51, "ideal 0.5", fontsize=7, ha="right")
ax.set_xticks(list(x)); ax.set_xticklabels(labels); ax.set_ylim(0, 1.12)
ax.set_title("Basys-3, 3 boards: automatic vs manual floorplan", fontsize=10)
ax.legend(fontsize=7, loc="upper left"); fig.tight_layout()
f1 = os.path.join(H, "figures", "lab_manual_vs_auto.png"); fig.savefig(f1, dpi=200); plt.close(fig)

# 2: drift test
fig, axs = plt.subplots(1, 2, figsize=(7.0, 2.8), sharey=False)
for ax, f, title in ((axs[0], "drift_off_b3.csv", "Recalibration OFF"),
                     (axs[1], "drift_on_b3.csv", "Recalibration ON (2 C threshold)")):
    R = rd(f); t = [float(r["t_s"]) for r in R]
    ax.plot(t, [float(r["temp_c"]) for r in R], color="#c0504d", label="die temperature (C)")
    ax.set_xlabel("time (s)", fontsize=8); ax.set_ylabel("temperature (C)", fontsize=8, color="#c0504d")
    ax.set_title(title, fontsize=9); ax.tick_params(labelsize=7)
    ax2 = ax.twinx()
    ax2.step(t, [int(r["recal_events"]) for r in R], where="post", color="#4f81bd", label="recalibrations")
    ax2.step(t, [int(r["hd_key"]) for r in R], where="post", color="#2e7d32", ls="--", label="key errors (HD)")
    ax2.set_ylim(-0.5, 8); ax2.set_ylabel("count", fontsize=8); ax2.tick_params(labelsize=7)
    if f.startswith("drift_on"):
        ax2.legend(fontsize=7, loc="center right")
fig.suptitle("Board 3 drift test: key errors stay 0/128", fontsize=10); fig.tight_layout()
f2 = os.path.join(H, "figures", "lab_drift_b3.png"); fig.savefig(f2, dpi=200); plt.close(fig)
for f in (f1, f2):
    shutil.copy(f, G)
print("saved", f1, f2)
