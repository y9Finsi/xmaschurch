#!/usr/bin/env python3
"""Repair only reversed cap indices in the project's derived stove/shower GLBs.

The side faces and authored cap normals point outward. Recorded evidence for
the defective caps: their triangles are almost exactly anti-aligned with
all three authored normals and adjacent shell faces have the same winding
along the rim, not opposite. Do not generalize this correction to other assets.
Dry-run is the default. Run with --write only after confirming the counts.
"""
import argparse
import json
from pathlib import Path
import struct

import numpy as np


TARGETS = (
    ("stove.glb", "potbelly-stove_0", (760, 36)),
    ("shower.glb", "shower-wall_4", (588, 20)),
)
DTYPE = {5121: "<u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}


def vectors(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-15)


def audit_edge_direction(positions, ids, changed):
    # Match by positions, not indices, because caps and shells intentionally
    # split their vertices at a sharp edge.
    rounded = np.round(positions.astype(float), decimals=6)
    _, weld = np.unique(rounded, axis=0, return_inverse=True)
    edges = {}
    for i, (a, b, c) in enumerate(weld[ids]):
        for x, y in ((a, b), (b, c), (c, a)):
            edges.setdefault(tuple(sorted((x, y))), []).append((i, x, y))
    good, bad = 0, 0
    for adjacent in edges.values():
        if len(adjacent) != 2 or ((adjacent[0][0] in changed) == (adjacent[1][0] in changed)):
            continue
        if adjacent[0][1:] == adjacent[1][1:]:
            bad += 1
        else:
            good += 1
    return good, bad


def repair(path, primitive, expected, write):
    data = bytearray(path.read_bytes())
    signature, version, size = struct.unpack_from("<4sII", data)
    assert signature == b"glTF" and version == 2 and size == len(data), path
    length, tag = struct.unpack_from("<I4s", data, 12)
    assert tag == b"JSON", path
    g = json.loads(data[20:20 + length])
    bin_start = 28 + length
    assert data[bin_start - 4:bin_start] == b"BIN\0", path
    mesh, = [m for m in g["meshes"] if m.get("name") == primitive]
    p, = mesh["primitives"]
    assert p.get("mode", 4) == 4 and set(p["attributes"]) == {"POSITION", "NORMAL"}, path

    def read(accessor, components):
        a = g["accessors"][accessor]
        view = g["bufferViews"][a["bufferView"]]
        offset = view.get("byteOffset", 0) + a.get("byteOffset", 0) + bin_start
        dtype = np.dtype(DTYPE[a["componentType"]])
        assert view["buffer"] == 0 and "sparse" not in a
        assert view.get("byteStride", components * dtype.itemsize) == components * dtype.itemsize
        return np.frombuffer(data, dtype=dtype, count=a["count"] * components, offset=offset).reshape(-1, components)

    positions = read(p["attributes"]["POSITION"], 3)
    normal = read(p["attributes"]["NORMAL"], 3)
    ids = read(p["indices"], 1).reshape(-1, 3)
    assert ids.shape[0] == expected[0]
    points = positions[ids]
    face = vectors(np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0]))
    dn = np.einsum("tvc,tc->tv", vectors(normal[ids]), face)
    severe = (dn < -.98).all(axis=1)
    bad = (dn.mean(axis=1) < -.025)
    if not bad.any():
        print(f"{path.name} {primitive}: already repaired, {len(ids)} triangles")
        return
    assert np.count_nonzero(severe) == expected[1] and np.array_equal(severe, bad), path
    changed = set(np.flatnonzero(severe).tolist())
    good_rim, bad_rim = audit_edge_direction(positions, ids, changed)
    assert bad_rim > 0 and good_rim == 0, (path, good_rim, bad_rim)
    changed_ids = np.flatnonzero(severe)
    ids[changed_ids] = ids[changed_ids][:, [0, 2, 1]]
    assert audit_edge_direction(positions, ids, changed) == (bad_rim, 0)
    print(f"{path.name} {primitive}: {len(changed)} cap triangles / {bad_rim} rim edges made outward")
    if write:
        temp = path.with_suffix(".glb.bake-tmp")
        temp.write_bytes(data)
        temp.replace(path)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--directory", type=Path, default=Path("assets/world_rework_art/final_rooms"))
    p.add_argument("--write", action="store_true")
    args = p.parse_args()
    for file, prim, expected in TARGETS:
        repair(args.directory / file, prim, expected, args.write)


if __name__ == "__main__":
    main()
