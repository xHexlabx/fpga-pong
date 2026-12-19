#!/usr/bin/env python3
"""
frames_to_png.py - turn the testbench's frame dumps into pictures.

tb_tt.v writes each checked frame to sim/out/<name>.ppm, 640x480, as read off
the Tiny VGA pins. Every one is saved as sim/out/<name>.png.

    python3 sim/frames_to_png.py            # every .ppm in sim/out
    python3 sim/frames_to_png.py a b        # just these names
"""
import os
import sys

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
W, H = 640, 480
HEADER = b"P6\n640 480\n255\n"

def load(name):
    with open(os.path.join(OUT, name + ".ppm"), "rb") as f:
        data = f.read()
    if not data.startswith(HEADER) or len(data) != len(HEADER) + W * H * 3:
        raise SystemExit(f"{name}.ppm: not a whole 640x480 frame")
    return np.frombuffer(data, dtype=np.uint8, offset=len(HEADER)).reshape(H, W, 3)

def main(names):
    if not names:
        names = sorted(n[:-4] for n in os.listdir(OUT) if n.endswith(".ppm"))
    for n in names:
        Image.fromarray(load(n)).save(os.path.join(OUT, n + ".png"))
    print(f"wrote {len(names)} frame(s) to {OUT}")

if __name__ == "__main__":
    main(sys.argv[1:])
