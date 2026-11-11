#!/usr/bin/env python3
"""
=============================================================================
Script: uart_interface.py
Description: Host-to-FPGA Serial Communication Interface for Basys-3
Reference: "C4TERO PUF", IEEE TCSI 2025 & Implementation Plan (Step 10 & 11)
=============================================================================
"""

import sys
import time

try:
    import serial
    HAS_SERIAL = True
except ImportError:
    HAS_SERIAL = False

class C4TEROUartClient:
    def __init__(self, port='COM3', baudrate=115200, timeout=1.0):
        self.port = port
        self.baudrate = baudrate
        self.timeout = timeout
        self.ser = None

    def connect(self):
        if not HAS_SERIAL:
            print("[WARN] pyserial module not found. Run: pip install pyserial")
            return False
        try:
            self.ser = serial.Serial(self.port, self.baudrate, timeout=self.timeout)
            time.sleep(0.5)
            print(f"[INFO] Connected to Digilent Basys-3 on {self.port} at {self.baudrate} baud.")
            return True
        except Exception as e:
            print(f"[ERROR] Failed to open port {self.port}: {e}")
            return False

    def close(self):
        if self.ser and self.ser.is_open:
            self.ser.close()
            print("[INFO] Port closed.")

    def read_puf_bit(self, cell_idx, bit_idx):
        """
        Sends single evaluation command:
          0x00..0x3F for bit 0, 0x40..0x7F for bit 1.
        Returns single bit (0 or 1).
        """
        assert 0 <= cell_idx < 64
        assert bit_idx in [0, 1]
        cmd = cell_idx | (bit_idx << 6)
        self.ser.write(bytes([cmd]))
        resp = self.ser.read(1)
        if not resp:
            raise TimeoutError("No response from PUF controller.")
        return resp[0] & 1

    def run_toggle_test(self):
        """Runs Step 6: 100-evaluation toggle test on current cell/conf."""
        self.ser.write(bytes([0x90]))
        resp = self.ser.read(1)
        if not resp:
            raise TimeoutError("No response for toggle test.")
        return resp[0]

    def set_config_override(self, conf):
        """Forces manual config override to conf (0..7)."""
        assert 0 <= conf < 8
        cmd = 0xC0 | conf
        self.ser.write(bytes([cmd]))
        ack = self.ser.read(1)
        return ack == b'\xAA'

    def clear_config_override(self):
        """Returns cell control back to Distributed RAM config memory."""
        self.ser.write(bytes([0xDF]))
        ack = self.ser.read(1)
        return ack == b'\xAA'

    def write_config_ram(self, addr, conf):
        """
        Programs configuration into the 128x3 distributed RAM.
        addr: 0..127 (7 bits), conf: 0..7 (3 bits).
        """
        assert 0 <= addr < 128
        assert 0 <= conf < 8
        self.ser.write(bytes([0x80, addr, conf]))
        ack = self.ser.read(1)
        return ack == b'\x55'

    def set_waiting_time_mode(self, short_wait):
        """Toggles between 6 ms (0) and 0.1 ms (1) settling time."""
        self.ser.write(bytes([0xB0]))
        resp = self.ser.read(1)
        return resp[0] if resp else None

    def read_entire_128bit_response(self):
        """Reads all 128 response bits (2 bits per cell across 64 cells)."""
        bits = []
        # Bit 1 (cells 0..63)
        for c in range(64):
            b = self.read_puf_bit(c, bit_idx=0)
            bits.append(b)
        # Bit 2 (cells 0..63)
        for c in range(64):
            b = self.read_puf_bit(c, bit_idx=1)
            bits.append(b)
        return bits

if __name__ == '__main__':
    print("UART Client module ready. Connect hardware to run live tests.")
