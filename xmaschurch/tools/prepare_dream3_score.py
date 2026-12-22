#!/usr/bin/env python3
"""Rebuild the two Dream 3 stems from the user's untouched Add-Ons source.

Requires numpy and python-soundfile (Vorbis support). This is an offline authoring
tool; the game ships the resulting stems and does not run Python.
"""

from pathlib import Path
import argparse

import numpy as np
import soundfile as sf


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/dream3/sound/dream3_add_ons.ogg"
BEAT = 60.0 / 65.0
BARS = 8
LOOP_SECONDS = BEAT * 4 * BARS
WAIT_LOOP_START = 37.961538
GRIND_SOURCE_START = 143.15
WINDOW = 0.81


def phrase(x, rate, output_start, loop_start):
    """Replace the tail, not the start, with the incoming phrase's pickup.

    Both pickups are exactly eight bars apart. Smoothstep has zero slope at
    its ends and the last sample remains the one before the loop point.
    """
    into = round(loop_start * rate)
    end = into + round(LOOP_SECONDS * rate)
    size = round(WINDOW * rate)
    raw = x[round(output_start * rate):end].copy()
    w = np.linspace(0.0, 1.0, size, dtype=np.float32)[:, None]
    w = w * w * (3.0 - 2.0 * w)
    raw[-size:] = (1.0 - w) * raw[-size:] + w * x[into-size:into]
    return raw, into - round(output_start * rate)


def encode_and_verify(path, stem, rate, loop):
    sf.write(path, stem, rate, format="OGG", subtype="VORBIS",
             compression_level=0.30)
    decoded, out_rate = sf.read(path, dtype="float32", always_2d=True)
    assert out_rate == rate and len(decoded) == len(stem), path
    peak = float(np.max(np.abs(decoded)))
    seam = float(np.max(np.abs(decoded[loop] - decoded[-1])))
    joints = np.concatenate((decoded[-1500:], decoded[loop:loop+1500]))
    neighbors = float(np.quantile(np.abs(np.diff(joints, axis=0)), 0.997))
    assert peak < 0.95, (path, "clipped stem", peak)
    assert seam <= 1.75 * neighbors, (path, "loop discontinuity", seam, neighbors)
    print(f"{path.name}: length={len(decoded)/rate:.8f}s loop={loop/rate:.8f}s "
          f"seam_delta={seam:.6f} nearby_p99.7={neighbors:.6f} peak={20*np.log10(peak):.2f}dBFS")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path,
                        help="Output directory (two stem files; never the source name)")
    args = parser.parse_args()
    x, rate = sf.read(SOURCE, dtype="float32", always_2d=True)
    assert x.shape[1] == 2 and rate == 44100 and len(x) / rate > 199
    args.output.mkdir(parents=True, exist_ok=True)
    for name, start, loop in (
        ("dream3_waiting.ogg", 0.0, WAIT_LOOP_START),
        ("dream3_garage_grind.ogg", GRIND_SOURCE_START, GRIND_SOURCE_START),
    ):
        stem, into = phrase(x, rate, start, loop)
        encode_and_verify(args.output / name, stem, rate, into)


if __name__ == "__main__":
    main()
