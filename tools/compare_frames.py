"""Compare framebuffer signatures emitted by review.gd --mode=hash."""
import argparse
from pathlib import Path


def frames(path):
    raw = path.read_bytes()
    encoding = "utf-16" if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig"
    result = {}
    for line in raw.decode(encoding).splitlines():
        if line.startswith("PIX "):
            _, key, digest = line.split()
            if key in result:
                raise ValueError(f"Repeated capture {key} in {path}")
            if len(bytes.fromhex(digest)) != 32:
                raise ValueError(f"Invalid SHA-256 in {path}")
            result[key] = digest
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("optimized", type=Path)
    args = parser.parse_args()
    expected = {f"{fuel}-{form}-{phase:02d}" for fuel in range(4) for form in range(5) for phase in range(8)}
    a, b = frames(args.original), frames(args.optimized)
    if a.keys() != expected or b.keys() != expected:
        raise SystemExit(f"Incomplete capture set. Expected {len(expected)}, read {len(a)} and {len(b)}.")
    changes = sorted(key for key in a if a[key] != b[key])
    if changes:
        raise SystemExit("Changed captures: "+", ".join(changes))
    print(f"{len(expected)} complete framebuffers matched byte for byte.")
