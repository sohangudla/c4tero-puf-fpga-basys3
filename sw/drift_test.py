#!/usr/bin/env python3
"""
Novelty experiment on hardware: key stability while the die temperature
changes, with and without the on-chip XADC-triggered recalibration.

Procedure (run twice on the same board: --mode off, then --mode on):
  1. load the calibrated Conf table (results/<board>/conf.csv from campaign.py)
  2. read the reference key with TMV11 at room temperature
  3. set the drift threshold and switch automatic recalibration on/off
  4. warm the board slowly (hair dryer / heat gun at a distance, or a fan to
     cool it) while the script logs every --period seconds:
       die temperature, VCCINT, recalibration events, HD(key, reference)
  5. Ctrl+C to stop. Log: results/<board>/drift_<mode>.csv

The Basys-3 part is commercial grade (0..85 degC junction): stay well below
85 degC. VCCINT is fixed on the Basys-3, so only temperature can be varied.
"""

import argparse
import csv
import os
import time

from uart_interface import C4TEROUartClient


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", required=True)
    ap.add_argument("--board", required=True)
    ap.add_argument("--mode", choices=["on", "off"], required=True, help="automatic recalibration")
    ap.add_argument("--thr-c", type=float, default=4.0, help="drift threshold in degC")
    ap.add_argument("--period", type=float, default=10.0, help="seconds between samples")
    ap.add_argument("--max-c", type=float, default=75.0, help="stop above this die temperature")
    args = ap.parse_args()

    out = os.path.join("results", args.board)
    conf_path = os.path.join(out, "conf.csv")
    cl = C4TEROUartClient(args.port, timeout=3)
    if not cl.connect():
        return 1
    try:
        rows = list(csv.DictReader(open(conf_path)))
        cl.set_auto(False)
        cl.load_conf([(int(r["conf"]), int(r["flip"])) for r in rows])
        ref = cl.read_key(tmv=True)
        x = cl.xadc()
        print(f"reference key read at {x['temp_c']:.1f} degC")
        cl.set_temp_threshold(round(args.thr_c * 4096 / 503.975))
        cl.recalibrate()                                   # sets the temperature reference now
        cl.set_auto(args.mode == "on")
        print(f"automatic recalibration {args.mode}, threshold {args.thr_c} degC. Start warming the board.")

        log = os.path.join(out, f"drift_{args.mode}.csv")
        with open(log, "w", newline="") as fp:
            w = csv.writer(fp)
            w.writerow(["t_s", "temp_c", "vccint_v", "recal_events", "last_fixed", "last_failed", "hd_key"])
            t0 = time.time()
            while True:
                st = cl.status()
                while st["engine_busy"]:
                    time.sleep(0.5)
                    st = cl.status()
                key = cl.read_key(tmv=True)
                x = cl.xadc()
                hd = sum(a != b for a, b in zip(key, ref))
                w.writerow([round(time.time() - t0, 1), round(x["temp_c"], 2), round(x["vccint_v"], 4),
                            st["recal_events"], st["last_fixed"], st["last_failed"], hd])
                fp.flush()
                print(f"{time.time() - t0:7.0f} s  {x['temp_c']:5.1f} degC  events {st['recal_events']:3d}  "
                      f"HD to reference {hd:3d}/128")
                if x["temp_c"] > args.max_c:
                    print("temperature limit reached, stopping")
                    break
                time.sleep(args.period)
    except KeyboardInterrupt:
        print("stopped")
    finally:
        cl.set_auto(False)
        cl.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
