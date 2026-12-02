#!/usr/bin/env python3
"""
Host client for the C4TERO PUF on the Basys-3 (UART protocol v2, see
rtl/puf_controller.v). Needs pyserial:  pip install pyserial

Examples
  python sw/uart_interface.py --port COM4 ping
  python sw/uart_interface.py --port COM4 key --tmv
  python sw/uart_interface.py --port COM4 xadc
  python sw/uart_interface.py --port COM4 measure --cell 5 --conf 3 --n 500
  python sw/uart_interface.py --port COM4 enroll            (about 26 min)
  python sw/uart_interface.py --port COM4 recal
  python sw/uart_interface.py --port COM4 auto on --thr-c 4
  python sw/uart_interface.py --port COM4 dump-conf --out results/conf_board1.csv
  python sw/uart_interface.py --port COM4 load-conf --inp results/conf_board1.csv
"""

import argparse
import csv
import sys
import time

try:
    import serial
except ImportError:
    serial = None

PING_REPLY = 0xC4


def temp_c(code):
    """XADC temperature code (12-bit) -> degC (UG480)."""
    return code * 503.975 / 4096.0 - 273.15


def volts(code):
    """XADC supply code (12-bit) -> V."""
    return code * 3.0 / 4096.0


class C4TEROUartClient:
    def __init__(self, port="COM3", baudrate=115200, timeout=0.5):
        self.port, self.baudrate, self.timeout = port, baudrate, timeout
        self.ser = None

    # ------------------------------------------------------------------ link
    def connect(self):
        if serial is None:
            print("[ERROR] pyserial is not installed: pip install pyserial")
            return False
        try:
            self.ser = serial.Serial(self.port, self.baudrate, timeout=self.timeout)
            time.sleep(0.2)
            self.ser.reset_input_buffer()
            return True
        except Exception as e:  # serial.SerialException and OS errors
            print(f"[ERROR] cannot open {self.port}: {e}")
            return False

    def close(self):
        if self.ser and self.ser.is_open:
            self.ser.close()

    def _cmd(self, data, nreply, timeout=None):
        # The port timeout is never changed here: on Windows that reconfigures
        # the port and can drop a command that is still being sent.
        self.ser.reset_input_buffer()          # drop any stray bytes
        self.ser.write(bytes(data))
        self.ser.flush()                       # wait until the command is fully sent
        deadline = time.time() + (timeout if timeout is not None else self.timeout)
        r = b""
        while len(r) < nreply and time.time() < deadline:
            r += self.ser.read(nreply - len(r))
        if len(r) != nreply:
            raise TimeoutError(f"command {data[0]:#04x}: expected {nreply} byte(s), got {len(r)}")
        return r

    # -------------------------------------------------------------- commands
    def ping(self):
        return self._cmd([0xFF], 1)[0] == PING_REPLY

    def read_puf_bit(self, cell_idx, bit_idx):
        """Single raw evaluation of entry {bit_idx, cell_idx} (no f applied)."""
        assert 0 <= cell_idx < 64 and bit_idx in (0, 1)
        return self._cmd([cell_idx | (bit_idx << 6)], 1)[0] & 1

    def write_conf(self, addr, conf, flip=0):
        assert 0 <= addr < 128 and 0 <= conf < 8 and flip in (0, 1)
        return self._cmd([0x80, addr, (flip << 3) | conf], 1)[0] == 0x55

    def read_conf(self, addr):
        """Returns (conf, flip) of Conf memory entry addr."""
        b = self._cmd([0x81, addr], 1)[0]
        return b & 7, (b >> 3) & 1

    def toggle_test(self):
        return self._cmd([0x90], 1, timeout=5)[0]

    def resync(self, wait_s=30.0):
        """Ping until the board answers 0xC4 (it may still be finishing a job)."""
        end = time.time() + wait_s
        while time.time() < end:
            self.ser.reset_input_buffer()
            self.ser.write(bytes([0xFF]))
            self.ser.flush()
            t, r = time.time() + 1.0, b""
            while time.time() < t and not r.endswith(bytes([PING_REPLY])):
                r += self.ser.read(1)
            if r.endswith(bytes([PING_REPLY])):
                time.sleep(0.05)
                self.ser.reset_input_buffer()
                return True
        return False

    def measure(self, cell, conf, n, short_wait=False, retries=3):
        """n evaluations of cell with Conf conf; returns the number of ones.
        If a command is lost on the USB link, re-sync with pings and repeat it."""
        assert 0 <= cell < 64 and 0 <= conf < 8 and 1 <= n <= 65535
        wait_s = n * (0.0001 if short_wait else 0.006) + 5.0
        for attempt in range(retries + 1):
            try:
                r = self._cmd([0x91, cell | (0x40 if short_wait else 0), conf, n >> 8, n & 0xFF], 2,
                              timeout=wait_s)
                return (r[0] << 8) | r[1]
            except TimeoutError:
                if attempt == retries:
                    raise
                print(f"\n   [retry] no reply for cell {cell} Conf {conf} "
                      f"({'0.1 ms' if short_wait else '6 ms'}), re-syncing and repeating")
                if not self.resync():
                    raise

    def tmv_bit(self, addr):
        return self._cmd([0xA1, addr], 1)[0] & 1

    def toggle_wait_mode(self):
        return self._cmd([0xB0], 1)[0]

    def force_conf(self, conf):
        return self._cmd([0xC0 | conf], 1)[0] == 0xAA

    def release_conf(self):
        return self._cmd([0xDF], 1)[0] == 0xAA

    def read_key(self, tmv=False, retries=3):
        """128-bit key as a list of bits (index k = cell k%64, bit k//64), f applied.
        If the command is lost on the USB link, re-sync with pings and repeat it."""
        for attempt in range(retries + 1):
            try:
                r = self._cmd([0xE1 if tmv else 0xE0], 16, timeout=15 if tmv else 3)
                return [(r[k // 8] >> (k % 8)) & 1 for k in range(128)]
            except TimeoutError:
                if attempt == retries:
                    raise
                print(f"\n   [retry] no reply for key read ({'TMV11' if tmv else 'single'}), re-syncing and repeating")
                if not self.resync():
                    raise

    def xadc(self):
        r = self._cmd([0xF0], 6)
        t, vi, va = ((r[0] << 8) | r[1]), ((r[2] << 8) | r[3]), ((r[4] << 8) | r[5])
        return {"temp_code": t, "temp_c": temp_c(t), "vccint_code": vi, "vccint_v": volts(vi),
                "vccaux_code": va, "vccaux_v": volts(va)}

    def enroll(self, timeout_s=3600):
        """On-chip enrollment (Fig. 6). About 26 min with N = 500."""
        return self._cmd([0xF2], 1, timeout=timeout_s)[0] == 0x5A

    def recalibrate(self, timeout_s=120):
        r = self._cmd([0xF3], 3, timeout=timeout_s)
        return {"unstable": r[0], "fixed": r[1], "failed": r[2]}

    def set_temp_threshold(self, codes):
        return self._cmd([0xF4, (codes >> 8) & 0xF, codes & 0xFF], 1)[0] == 0x55

    def set_vccint_threshold(self, codes):
        return self._cmd([0xF7, (codes >> 8) & 0xF, codes & 0xFF], 1)[0] == 0x55

    def set_auto(self, on):
        return self._cmd([0xF5, 1 if on else 0], 1)[0] == 0x55

    def status(self):
        r = self._cmd([0xF6], 8)
        tref = (r[5] << 8) | r[6]
        return {"auto": r[0] & 1, "engine_busy": (r[0] >> 1) & 1, "ref_valid": (r[0] >> 2) & 1,
                "recal_events": r[1], "last_unstable": r[2], "last_fixed": r[3], "last_failed": r[4],
                "temp_ref_code": tref, "temp_ref_c": temp_c(tref), "drift": r[7] & 1}

    def dump_conf(self):
        return [self.read_conf(a) for a in range(128)]

    def load_conf(self, table):
        return all(self.write_conf(a, c, f) for a, (c, f) in enumerate(table))


def key_hex(bits):
    return "".join(f"{sum(bits[k + b] << b for b in range(8)):02X}" for k in range(0, 128, 8))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", required=True)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("ping")
    k = sub.add_parser("key"); k.add_argument("--tmv", action="store_true")
    sub.add_parser("xadc")
    sub.add_parser("status")
    m = sub.add_parser("measure")
    m.add_argument("--cell", type=int, required=True); m.add_argument("--conf", type=int, required=True)
    m.add_argument("--n", type=int, default=500); m.add_argument("--short", action="store_true")
    sub.add_parser("toggle")
    sub.add_parser("enroll")
    sub.add_parser("recal")
    a = sub.add_parser("auto"); a.add_argument("state", choices=["on", "off"])
    a.add_argument("--thr-c", type=float, default=None, help="temperature drift threshold in degC")
    d = sub.add_parser("dump-conf"); d.add_argument("--out", required=True)
    l = sub.add_parser("load-conf"); l.add_argument("--inp", required=True)
    args = ap.parse_args()

    cl = C4TEROUartClient(args.port)
    if not cl.connect():
        return 1
    try:
        if args.cmd == "ping":
            print("PUF controller found" if cl.ping() else "unexpected reply")
        elif args.cmd == "key":
            print(key_hex(cl.read_key(args.tmv)))
        elif args.cmd == "xadc":
            x = cl.xadc()
            print(f"die temperature {x['temp_c']:.1f} degC, VCCINT {x['vccint_v']:.3f} V, VCCAUX {x['vccaux_v']:.3f} V")
        elif args.cmd == "status":
            print(cl.status())
        elif args.cmd == "measure":
            print(cl.measure(args.cell, args.conf, args.n, args.short), "ones of", args.n)
        elif args.cmd == "toggle":
            print(cl.toggle_test(), "ones of 100")
        elif args.cmd == "enroll":
            print("enrolling (about 26 minutes) ...")
            print("done" if cl.enroll() else "unexpected reply")
        elif args.cmd == "recal":
            print(cl.recalibrate())
        elif args.cmd == "auto":
            if args.thr_c is not None:
                cl.set_temp_threshold(round(args.thr_c * 4096 / 503.975))
            print("ok" if cl.set_auto(args.state == "on") else "unexpected reply")
        elif args.cmd == "dump-conf":
            with open(args.out, "w", newline="") as fp:
                w = csv.writer(fp); w.writerow(["entry", "conf", "flip"])
                for i, (c, f) in enumerate(cl.dump_conf()):
                    w.writerow([i, c, f])
            print("saved", args.out)
        elif args.cmd == "load-conf":
            rows = list(csv.DictReader(open(args.inp)))
            ok = cl.load_conf([(int(r["conf"]), int(r["flip"])) for r in rows])
            print("loaded" if ok else "write failed")
    finally:
        cl.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
