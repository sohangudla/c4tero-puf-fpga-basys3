#!/usr/bin/env python3
"""
Measurement campaign on one Basys-3 board (paper Sec. III-B and IV-A).

Steps (all raw data saved under results/<board>/):
  1. native Conf (000 for bit 1, 011 for bit 2): N_KEYS key reads -> keys_native.csv
  2. alpha campaign: every cell x Conf x {6 ms, 0.1 ms} x N evaluations
     (64 x 8 x 2 x 500 = 512,000 evaluations, about 26 min)      -> campaign.csv
  3. host calibration (sw/calibration.py, Fig. 6), Conf memory written -> conf.csv
  4. calibrated keys: N_KEYS single reads and N_TMV TMV11 reads   -> keys_cal.csv, keys_tmv.csv
  5. die temperature / VCCINT logged at each step                -> meta.json

Usage:
  python sw/campaign.py --port COM4 --board board1
  python sw/campaign.py --port COM4 --board board1 --n 500 --keys 100 --tmv 20
Then: python sw/evaluate.py results/board1 results/board2 results/board3
"""

import argparse
import csv
import json
import os
import time

import numpy as np

from calibration import alpha_from_counts, select_optimal_configurations
from uart_interface import C4TEROUartClient

NATIVE = [(0, 0)] * 64 + [(3, 0)] * 64      # (conf, flip) per entry


def save_keys(path, keys):
    with open(path, "w", newline="") as fp:
        w = csv.writer(fp)
        w.writerow([f"b{k}" for k in range(128)])
        w.writerows(keys)


def log_env(cl, meta, tag):
    x = cl.xadc()
    meta.setdefault("environment", []).append(
        {"step": tag, "time": time.strftime("%Y-%m-%d %H:%M:%S"),
         "temp_c": round(x["temp_c"], 2), "vccint_v": round(x["vccint_v"], 4)})
    print(f"   [{tag}] die {x['temp_c']:.1f} degC, VCCINT {x['vccint_v']:.3f} V")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", required=True)
    ap.add_argument("--board", required=True, help="name used for results/<board>/")
    ap.add_argument("--n", type=int, default=500, help="evaluations per Conf and wait time (paper: 500)")
    ap.add_argument("--keys", type=int, default=100, help="single-evaluation key reads per setting")
    ap.add_argument("--tmv", type=int, default=20, help="TMV11 key reads")
    ap.add_argument("--skip-campaign", action="store_true", help="reuse results/<board>/campaign.csv")
    ap.add_argument("--native-only", action="store_true",
                    help="only step 1 (native keys, about 2 min): enough for the floorplan comparison")
    args = ap.parse_args()

    out = os.path.join("results", args.board)
    os.makedirs(out, exist_ok=True)
    cl = C4TEROUartClient(args.port, timeout=3)
    if not cl.connect():
        return 1
    meta = {"board": args.board, "port": args.port, "n": args.n}
    try:
        if not cl.ping():
            print("[ERROR] no reply to ping: is the protocol-v2 bitstream programmed?")
            return 1

        # 1 native
        print(">> 1/4 native configuration")
        cl.load_conf(NATIVE)
        log_env(cl, meta, "native")
        save_keys(os.path.join(out, "keys_native.csv"), [cl.read_key() for _ in range(args.keys)])
        if args.native_only:
            print(f">> native keys saved to {out}/ (--native-only: calibration skipped)")
            return 0

        # 2 alpha campaign
        camp = os.path.join(out, "campaign.csv")
        if not args.skip_campaign:
            print(f">> 2/4 alpha campaign: 64 cells x 8 Conf x 2 waits x {args.n} evaluations")
            log_env(cl, meta, "campaign start")
            t0 = time.time()
            with open(camp, "w", newline="") as fp:
                w = csv.writer(fp)
                w.writerow(["cell", "conf", "wait", "n", "ones"])
                for cell in range(64):
                    for conf in range(8):
                        w.writerow([cell, conf, "6ms", args.n, cl.measure(cell, conf, args.n, False)])
                        w.writerow([cell, conf, "0.1ms", args.n, cl.measure(cell, conf, args.n, True)])
                    fp.flush()
                    el = time.time() - t0
                    print(f"   cell {cell + 1}/64 done, {el / 60:.1f} min elapsed, "
                          f"~{el / (cell + 1) * (63 - cell) / 60:.1f} min left")
            log_env(cl, meta, "campaign end")

        # 3 calibration (host, identical to the on-chip engine)
        print(">> 3/4 calibration (Fig. 6)")
        ol = np.zeros((8, 64), dtype=int); os_ = np.zeros((8, 64), dtype=int); n = args.n
        for r in csv.DictReader(open(camp)):
            (ol if r["wait"] == "6ms" else os_)[int(r["conf"]), int(r["cell"])] = int(r["ones"])
            n = int(r["n"])
        alpha = alpha_from_counts(ol, os_, n)
        oc1, oc2, mem = select_optimal_configurations(alpha)
        meta["stable_oc1"] = int(np.sum(alpha[oc1, range(64)] == 0))
        meta["stable_oc2"] = int(np.sum(alpha[oc2, range(64)] == 0))
        print(f"   stable OC(i): {meta['stable_oc1']}/64, stable OC(i+64): {meta['stable_oc2']}/64")
        table = [(int(c), 0) for c in mem]
        cl.load_conf(table)
        with open(os.path.join(out, "conf.csv"), "w", newline="") as fp:
            w = csv.writer(fp); w.writerow(["entry", "conf", "flip"])
            for i, (c, f) in enumerate(table):
                w.writerow([i, c, f])

        # 4 calibrated keys
        print(">> 4/4 calibrated keys")
        log_env(cl, meta, "calibrated")
        save_keys(os.path.join(out, "keys_cal.csv"), [cl.read_key() for _ in range(args.keys)])
        save_keys(os.path.join(out, "keys_tmv.csv"), [cl.read_key(tmv=True) for _ in range(args.tmv)])
    finally:
        with open(os.path.join(out, "meta.json"), "w") as fp:
            json.dump(meta, fp, indent=2)
        cl.close()
    print(f">> saved to {out}/")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
