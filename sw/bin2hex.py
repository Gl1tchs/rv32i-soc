#!/usr/bin/env python3
"""Convert a flat binary image into a 32-bit little-endian Verilog $readmemh file."""
import struct
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <input.bin> <output.hex>", file=sys.stderr)
        return 1

    data = Path(sys.argv[1]).read_bytes()
    pad = (-len(data)) % 4
    if pad:
        data += b"\x00" * pad

    lines = [f"{word:08x}" for (word,) in struct.iter_unpack("<I", data)]
    Path(sys.argv[2]).write_text("\n".join(lines) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
