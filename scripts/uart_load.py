#!/usr/bin/env python3
"""Upload a flat RISC-V .bin image to the RV32I SoC over UART (RVBL protocol).

Protocol (115200 8N1, little-endian):
  Host -> FPGA:
    [4B] Magic   : "RVBL"
    [4B] Length  : uint32_t payload byte count (1 .. max_size)
    [NB] Payload : raw .bin image
    [4B] CRC-32  : IEEE 802.3 CRC-32 over (Length || Payload)

  FPGA -> Host:
    [1B] Preamble: 0xA5
    [1B] Status  : 'K' OK, 'L' length error, 'C' CRC mismatch, 'T' timeout

Works with pyserial if installed, or falls back to Python's stdlib termios on macOS/Linux.
"""

from __future__ import annotations

import argparse
import glob
import os
import select
import shutil
import struct
import subprocess
import sys
import time
import zlib
from pathlib import Path

MAGIC = b"RVBL"
RSP_PREAMBLE = 0xA5
STATUS_MESSAGES = {
    ord("K"): ("OK", "Image programmed, CRC-32 verified, CPU rebooted."),
    ord("L"): ("LENGTH_ERR", "Image length was 0 or exceeded FPGA IMEM capacity."),
    ord("C"): ("CRC_ERR", "CRC-32 mismatch detected by FPGA. Retry upload."),
    ord("T"): ("TIMEOUT", "FPGA inter-byte receive timeout expired. Retry upload."),
}


class PosixSerial:
    """Zero-dependency POSIX serial port wrapper using stdlib termios."""

    def __init__(self, port: str, baud: int) -> None:
        import termios

        self._termios = termios
        baud_const = getattr(termios, f"B{baud}", None)
        if baud_const is None:
            raise ValueError(
                f"Unsupported baud rate {baud} for stdlib termios (install pyserial for custom rates)"
            )

        self.fd = os.open(port, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
        try:
            attrs = termios.tcgetattr(self.fd)
            # Raw 8N1, no echo, no flow control
            attrs[0] = 0  # iflag
            attrs[1] = 0  # oflag
            attrs[2] = termios.CS8 | termios.CREAD | termios.CLOCAL  # cflag
            attrs[3] = 0  # lflag
            attrs[4] = baud_const  # ispeed
            attrs[5] = baud_const  # ospeed
            attrs[6][termios.VMIN] = 0
            attrs[6][termios.VTIME] = 0
            termios.tcsetattr(self.fd, termios.TCSANOW, attrs)
            termios.tcflush(self.fd, termios.TCIOFLUSH)
        except Exception:
            os.close(self.fd)
            raise

    def flush_input(self) -> None:
        self._termios.tcflush(self.fd, self._termios.TCIFLUSH)

    def write_all(self, data: bytes) -> None:
        view = memoryview(data)
        sent = 0
        while sent < len(view):
            _, writable, _ = select.select([], [self.fd], [], 2.0)
            if not writable:
                raise TimeoutError("Timed out writing to serial port")
            try:
                n = os.write(self.fd, view[sent:])
                sent += n
            except BlockingIOError:
                continue

    def drain(self) -> None:
        self._termios.tcdrain(self.fd)

    def read_some(self, max_bytes: int, timeout: float) -> bytes:
        readable, _, _ = select.select([self.fd], [], [], timeout)
        if not readable:
            return b""
        try:
            return os.read(self.fd, max_bytes)
        except BlockingIOError:
            return b""

    def close(self) -> None:
        os.close(self.fd)

    def __enter__(self) -> "PosixSerial":
        return self

    def __exit__(self, *_: object) -> None:
        self.close()


class PySerialWrapper:
    """Thin adapter around pyserial when available."""

    def __init__(self, port: str, baud: int) -> None:
        import serial  # type: ignore[import-not-found]

        self._ser = serial.Serial(port=port, baudrate=baud, timeout=0.05)

    def flush_input(self) -> None:
        self._ser.reset_input_buffer()

    def write_all(self, data: bytes) -> None:
        self._ser.write(data)

    def drain(self) -> None:
        self._ser.flush()

    def read_some(self, max_bytes: int, timeout: float) -> bytes:
        self._ser.timeout = timeout
        return self._ser.read(max_bytes)

    def close(self) -> None:
        self._ser.close()

    def __enter__(self) -> "PySerialWrapper":
        return self

    def __exit__(self, *_: object) -> None:
        self.close()


def open_serial(port: str, baud: int):
    try:
        import serial  # noqa: F401

        return PySerialWrapper(port, baud)
    except ImportError:
        return PosixSerial(port, baud)


def detect_port() -> str | None:
    """Auto-detect Tang Nano 20K USB-UART serial port."""
    candidates: list[str] = []
    if sys.platform == "darwin":
        for pat in ("/dev/cu.usbserial-*", "/dev/cu.usbmodem*"):
            candidates.extend(sorted(glob.glob(pat)))
    else:
        for pat in ("/dev/ttyUSB*", "/dev/ttyACM*"):
            candidates.extend(sorted(glob.glob(pat)))

    if not candidates:
        return None
    if len(candidates) == 1:
        return candidates[0]

    # Tang Nano 20K BL616 exposes 2 interfaces: interface 0 = JTAG, interface 1 = UART.
    # Prefer the second port if a ...0 / ...1 pair is present.
    for port in reversed(candidates):
        if port.endswith("1"):
            return port
    return candidates[-1]


def find_port_holders(port: str) -> list[tuple[str, str]]:
    """Return [(cmd, pid), ...] of other processes currently holding `port` open."""
    lsof = shutil.which("lsof")
    if not lsof:
        return []
    try:
        res = subprocess.run(
            [lsof, "-F", "pc", "--", port],
            capture_output=True,
            text=True,
            timeout=1.0,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return []

    holders: list[tuple[str, str]] = []
    cur_pid = ""
    my_pid = str(os.getpid())
    for line in res.stdout.splitlines():
        if line.startswith("p"):
            cur_pid = line[1:]
        elif line.startswith("c") and cur_pid and cur_pid != my_pid:
            holders.append((line[1:], cur_pid))
    return holders


def build_packet(payload: bytes) -> tuple[bytes, int]:
    header_len = struct.pack("<I", len(payload))
    crc = zlib.crc32(header_len + payload) & 0xFFFFFFFF
    packet = MAGIC + header_len + payload + struct.pack("<I", crc)
    return packet, crc


def wait_for_reply(ser, timeout: float) -> int | None:
    """Scan incoming UART bytes for [0xA5, status] (ignoring any stale pre-reset bytes)."""
    deadline = time.monotonic() + timeout
    saw_preamble = False

    while True:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return None
        chunk = ser.read_some(64, min(remaining, 0.05))
        for b in chunk:
            if not saw_preamble:
                if b == RSP_PREAMBLE:
                    saw_preamble = True
            else:
                return b


def run_monitor(ser) -> None:
    print("--- UART Monitor (Ctrl-C to exit) ---", flush=True)
    try:
        while True:
            data = ser.read_some(256, 0.1)
            if data:
                sys.stdout.write(data.decode("utf-8", errors="replace"))
                sys.stdout.flush()
    except KeyboardInterrupt:
        print("\n--- Monitor closed ---")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Upload a RISC-V .bin binary to the RV32I SoC over UART."
    )
    parser.add_argument("bin_file", type=Path, help="Path to flat .bin firmware file")
    parser.add_argument(
        "-p", "--port", default=None, help="Serial port (auto-detected if omitted)"
    )
    parser.add_argument(
        "-b",
        "--baud",
        type=int,
        default=115200,
        help="UART baud rate (default: 115200)",
    )
    parser.add_argument(
        "-t",
        "--timeout",
        type=float,
        default=3.0,
        help="Reply timeout in seconds (default: 3.0)",
    )
    parser.add_argument(
        "--max-size",
        type=int,
        default=16384,
        help="Maximum IMEM size in bytes (default: 16384)",
    )
    parser.add_argument(
        "-m",
        "--monitor",
        action="store_true",
        help="Open UART serial monitor immediately after successful upload",
    )
    args = parser.parse_args()

    if not args.bin_file.is_file():
        print(f"Error: binary file not found: {args.bin_file}", file=sys.stderr)
        return 1

    payload = args.bin_file.read_bytes()
    if len(payload) == 0:
        print("Error: binary file is empty.", file=sys.stderr)
        return 1
    if len(payload) > args.max_size:
        print(
            f"Error: binary size ({len(payload)} B) exceeds IMEM capacity ({args.max_size} B).",
            file=sys.stderr,
        )
        return 1

    port = args.port or detect_port()
    if not port:
        print(
            "Error: no USB-UART serial port found. Specify one with --port /dev/cu.usbserial-...",
            file=sys.stderr,
        )
        return 1

    holders = find_port_holders(port)
    if holders:
        desc = ", ".join(f"{cmd} (PID {pid})" for cmd, pid in holders)
        print(
            f"Error: serial port {port} is already open by {desc}.\n"
            "Close the serial monitor (e.g. Ctrl-T q in tio) before uploading, or use `make load MONITOR=1`.",
            file=sys.stderr,
        )
        return 1

    packet, crc = build_packet(payload)
    print(
        f"Uploading {args.bin_file} ({len(payload)} bytes, CRC-32=0x{crc:08X}) -> {port} @ {args.baud} baud"
    )

    t0 = time.monotonic()
    with open_serial(port, args.baud) as ser:
        ser.flush_input()

        # Stream packet in small chunks so progress updates smoothly
        chunk_size = 256
        total = len(packet)
        sent = 0
        while sent < total:
            chunk = packet[sent : sent + chunk_size]
            ser.write_all(chunk)
            sent += len(chunk)
            pct = (sent * 100) // total
            print(f"\r  Sending: {sent}/{total} bytes ({pct}%)", end="", flush=True)
        ser.drain()
        print()

        status = wait_for_reply(ser, args.timeout)
        elapsed = time.monotonic() - t0

        if status is None:
            print(
                f"Error: timed out after {args.timeout:.1f}s waiting for FPGA reply.\n"
                "Check that the UART bootloader bitstream is flashed, you selected the UART port (not JTAG),\n"
                "and no other serial monitor (tio, screen, minicom) is reading the same port.",
                file=sys.stderr,
            )
            return 1

        code, msg = STATUS_MESSAGES.get(
            status, ("UNKNOWN", f"Unexpected status byte 0x{status:02X}")
        )
        if status == ord("K"):
            print(f"[{code}] {msg} ({elapsed:.2f}s)")
            if args.monitor:
                run_monitor(ser)
            return 0

        print(f"Error [{code}]: {msg}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
