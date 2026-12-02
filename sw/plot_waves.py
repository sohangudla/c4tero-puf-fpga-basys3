#!/usr/bin/env python3
"""
Draws waveform images (PNG) from the VCD written by
    vivado -mode batch -source scripts/run_sim.tcl -tclargs tb_puf_top wave
No GUI needed. Usage:
    python sw/plot_waves.py sim/run/tb_puf_top/waves.vcd --out results/waves
Images (behavioural cell model, scaled times: 6 ms -> 4 us, 0.1 ms -> 0.2 us):
    wave_1_uart_ping.png        host sends 0xFF over UART, PUF answers 0xC4
    wave_2_evaluations.png      a few evaluations: en pulse, response, sample, count
    wave_3_full_run.png         whole test: enrollment, temperature ramp, recalibrations
    wave_4_recalibration.png    temperature steps -> XADC drift -> engine runs -> entries fixed
"""

import argparse
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


def read_vcd(path):
    """Returns {short_name: (width, [(time_ns, value), ...])} and the end time."""
    ids, sig, scope, tscale, t = {}, {}, [], 1.0, 0
    with open(path) as fp:
        for line in fp:
            w = line.split()
            if not w:
                continue
            if w[0] == "$timescale":
                spec = " ".join(w[1:]) if len(w) > 1 else next(fp).strip()
                spec = spec.replace("$end", "").strip()
                num = "".join(c for c in spec if c.isdigit()) or "1"
                unit = spec.lstrip("0123456789 ")
                tscale = int(num) * {"s": 1e9, "ms": 1e6, "us": 1e3, "ns": 1, "ps": 1e-3, "fs": 1e-6}[unit]
            elif w[0] == "$scope":
                scope.append(w[2])
            elif w[0] == "$upscope":
                scope.pop()
            elif w[0] == "$var":
                width, code, name = int(w[2]), w[3], w[4]
                full = "/".join(scope[1:] + [name])
                ids.setdefault(code, []).append(full)
                sig[full] = (width, [])
            elif w[0].startswith("#"):
                t = int(w[0][1:]) * tscale
            elif w[0][0] in "bBrR" and len(w) == 2:
                v = w[0][1:]
                val = float(v) if w[0][0] in "rR" else (int(v, 2) if set(v) <= {"0", "1"} else None)
                for n in ids.get(w[1], []):
                    sig[n][1].append((t, val))
            elif w[0][0] in "01xXzZ" and len(w[0]) > 1:
                val = int(w[0][0]) if w[0][0] in "01" else None
                for n in ids.get(w[0][1:], []):
                    sig[n][1].append((t, val))
    return sig, t


def find(sig, name):
    for k in sig:
        if k == name or k.endswith("/" + name):
            return k
    raise KeyError(name)


def first_rise(sig, name, nth=1, after=0.0):
    k = find(sig, name)
    count, prev = 0, 0
    for t, v in sig[k][1]:
        if t >= after and prev == 0 and v == 1:
            count += 1
            if count == nth:
                return t
        prev = v if v is not None else prev
    return None


def plot(sig, rows, t0, t1, unit, title, path):
    """rows: list of (signal name, label)."""
    scale = {"us": 1e3, "ms": 1e6}[unit]
    fig, axes = plt.subplots(len(rows), 1, figsize=(12, 0.75 * len(rows) + 1.2), sharex=True)
    for ax, (name, label) in zip(axes, rows):
        width, ch = sig[find(sig, name)]
        pts = [(t, v) for t, v in ch if t <= t1]
        start = [v for t, v in pts if t <= t0]
        xs = [t0] + [t for t, v in pts if t > t0] + [t1]
        ys = ([start[-1] if start else None] + [v for t, v in pts if t > t0])
        ys = ys + [ys[-1]]
        x = [v / scale for v in xs]
        y = [float("nan") if v is None else v for v in ys]
        if width == 1:
            ax.step(x, y, where="post", color="#1f5fbf", lw=1.2)
            ax.set_ylim(-0.3, 1.3); ax.set_yticks([0, 1])
        else:
            ax.step(x, y, where="post", color="#b8541b", lw=1.2)
            if len(x) < 40:                       # print bus values when sparse
                for xi, yi, xn in zip(x[:-1], y[:-1], x[1:]):
                    if yi == yi and xn - xi > (x[-1] - x[0]) / 60:
                        ax.text(xi, yi, f" {yi:g}", fontsize=7, va="bottom")
        ax.set_ylabel(label, rotation=0, ha="right", va="center", fontsize=8)
        ax.grid(alpha=0.3)
    axes[-1].set_xlabel(f"simulation time ({unit})")
    fig.suptitle(title, fontsize=10)
    fig.tight_layout()
    fig.savefig(path, dpi=130)
    plt.close(fig)
    print("saved", path)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("vcd")
    ap.add_argument("--out", default="results/waves")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    sig, tend = read_vcd(args.vcd)
    o = lambda f: os.path.join(args.out, f)

    # 1 UART: first command (ping 0xFF) and the reply 0xC4
    t_rx = first_rise(sig, "RsRx", 1, after=1) or 0
    t_rx = next((t for t, v in sig[find(sig, "RsRx")][1] if v == 0 and t > 100), 0)
    plot(sig, [("RsRx", "UART RX (host->PUF)"), ("RsTx", "UART TX (PUF->host)")],
         t_rx - 500, t_rx + 3500, "us", "UART: host sends ping 0xFF, PUF answers 0xC4 (8 clocks per bit in simulation)",
         o("wave_1_uart_ping.png"))

    # 2 evaluations of the 0x91 bulk measurement (2nd job of the measurement unit)
    t_m = first_rise(sig, "u_meas/busy", 2)
    plot(sig, [("u_meas/busy", "measurement busy"), ("arr_chal", "challenge (cell)"), ("eff_conf", "Conf"),
               ("u_meas/arr_en", "en"), ("u_meas/arr_resp", "PUF response"), ("u_meas/resp_sync", "synchronised"),
               ("u_meas/smp_valid", "sample strobe"), ("u_meas/ones", "count of ones")],
         t_m - 200, t_m + 22000, "us",
         "PUF evaluations: en high for the waiting time (6 ms scaled to 4 us), then the response is sampled and counted",
         o("wave_2_evaluations.png"))

    # 3 whole run
    plot(sig, [("env_temp", "die temperature (C)"), ("u_xadc/temp_code", "XADC code"), ("u_engine/drift", "drift"),
               ("u_ctrl/auto_en", "auto mode"), ("u_engine/busy", "engine busy"), ("u_engine/progress", "engine cell/entry"),
               ("u_engine/st_events", "recalibrations")],
         0, tend, "ms", "Whole test: enrollment (Fig. 6, on-chip), key reads, then 25->70 C ramp with automatic recalibration",
         o("wave_3_full_run.png"))

    # 4 recalibration zoom
    t_r = first_rise(sig, "u_ctrl/auto_en", 1) or 0
    plot(sig, [("env_temp", "die temperature (C)"), ("u_xadc/temp_code", "XADC code"), ("u_engine/drift", "drift"),
               ("u_engine/busy", "engine busy"), ("u_engine/st_fixed", "entries fixed (run)"),
               ("u_engine/st_events", "recalibrations")],
         t_r - 1e6, tend, "ms",
         "Novelty: each 5 C step -> XADC sees drift -> engine re-checks all 128 bits and fixes the unstable ones",
         o("wave_4_recalibration.png"))


if __name__ == "__main__":
    main()
