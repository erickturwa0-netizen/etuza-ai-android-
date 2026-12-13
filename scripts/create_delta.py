#!/usr/bin/env python3
"""Create an ETP1 APK delta. Uses 16 KiB exact-block copies plus compressed inserts."""
import argparse, base64, hashlib, json, struct, zlib
from pathlib import Path

BLOCK = 16 * 1024

def build(base_path: Path, target_path: Path, output_path: Path):
    base = base_path.read_bytes()
    target = target_path.read_bytes()
    index = {}
    for off in range(0, len(base), BLOCK):
        chunk = base[off:off + BLOCK]
        if len(chunk) == BLOCK:
            index.setdefault(hashlib.sha256(chunk).digest(), []).append(off)

    ops = []
    for off in range(0, len(target), BLOCK):
        chunk = target[off:off + BLOCK]
        candidates = index.get(hashlib.sha256(chunk).digest(), [])
        match = next((p for p in candidates if base[p:p + len(chunk)] == chunk), None)
        if match is not None:
            ops.append(["c", match, len(chunk)])
        else:
            ops.append(["d", base64.b64encode(zlib.compress(chunk, 9)).decode("ascii")])

    payload = zlib.compress(json.dumps(ops, separators=(",", ":")).encode(), 9)
    header = b"ETP1" + struct.pack(">Q", len(target)) + hashlib.sha256(base).digest() + hashlib.sha256(target).digest()
    output_path.write_bytes(header + payload)
    print(f"Created {output_path}: {len(output_path.stat().st_size.to_bytes(1,'big')) if False else output_path.stat().st_size} bytes (base {len(base)}, target {len(target)})")

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--base", required=True)
    p.add_argument("--target", required=True)
    p.add_argument("--output", required=True)
    a = p.parse_args()
    build(Path(a.base), Path(a.target), Path(a.output))
