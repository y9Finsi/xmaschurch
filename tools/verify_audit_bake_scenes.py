#!/usr/bin/env python3
"""Compare staged dressing scenes to committed-form scene data, not Dummy's GPU state."""
import argparse
from pathlib import Path
import re
import struct
import sys

BASE = Path("scenes/environment/static_world")
SCENES = ("chapel_dressing_baked.tscn", "winter_yard_baked.tscn")
HEADER = re.compile(r'^\[(gd_scene|ext_resource|sub_resource|node|connection)\b')
ATTR = re.compile(r'\b([\w]+)="([^"]*)"')
RESOURCE_REF = re.compile(r'\b(ExtResource|SubResource)\("([^"]+)"\)')
UNIQUE_ID = re.compile(r'\bunique_id=\d+ ?')
BUFFER = re.compile(r'^buffer = PackedFloat32Array\((.*?)\)$')


def decode_scene(path):
    external = {}
    internal = {}
    sections = []
    buffers = []
    header = ""
    for line in path.read_text().splitlines():
        if not line:
            continue
        match = HEADER.match(line)
        if match:
            header = match[1]
            attrs = dict(ATTR.findall(line))
            if header == "ext_resource":
                external[attrs["id"]] = (attrs["type"], attrs["path"])
                continue
            if header == "sub_resource":
                internal[attrs["id"]] = str(len(internal))
                line = line.replace(attrs["id"], internal[attrs["id"]])
            line = UNIQUE_ID.sub("", line).replace(" ]", "]")
        elif line.startswith("buffer = "):
            if header != "sub_resource":
                raise ValueError(f"{path}: MultiMesh buffer not in a sub-resource")
            match = BUFFER.fullmatch(line)
            if not match:
                raise ValueError(f"{path}: Unexpected MultiMesh buffer syntax")
            numbers = tuple(float(part.strip()) for part in match[1].split(","))
            if not numbers or len(numbers) % 12:
                raise ValueError(f"{path}: Malformed MultiMesh transform rows")
            buffers.append((len(sections), numbers))
            line = "buffer = <checked separately>"

        sections.append(line)

    def remap(match):
        if match[1] == "ExtResource":
            return f'ExtResource("{external[match[2]][1]}")'
        return f'SubResource("{internal[match[2]]}")'

    scene = tuple(RESOURCE_REF.sub(remap, line) for line in sections)
    return (tuple(sorted(external.values())), scene, buffers)


def compare(original, staged):
    left_ext, left_scene, left_buffers = decode_scene(original)
    right_ext, right_scene, right_buffers = decode_scene(staged)
    if left_ext != right_ext:
        print("External resource delta:", set(left_ext) ^ set(right_ext), file=sys.stderr)
        return False
    if left_scene != right_scene:
        for i, pair in enumerate(zip(left_scene, right_scene)):
            if pair[0] != pair[1]:
                print(f"{staged.name} record {i}: expected {pair[0][:180]!r}, got {pair[1][:180]!r}", file=sys.stderr)
                break
        print(f"Scene line counts: {len(left_scene)} / {len(right_scene)}", file=sys.stderr)
        return False
    if len(left_buffers) != len(right_buffers):
        print(f"Different number of MultiMesh buffers: {staged.name}", file=sys.stderr)
        return False

    max_diff = 0.0
    instances = 0
    for (li, lb), (ri, rb) in zip(left_buffers, right_buffers):
        if li != ri or len(lb) != len(rb):
            print(f"MultiMesh partition changed at records {li} / {ri}: {staged.name}", file=sys.stderr)
            return False
        # Older baked scenes used 9 significant decimal digits; compare the
        # float32 values Godot actually reads rather than display precision.
        format_ = f"<{len(lb)}f"
        lb = struct.unpack(format_, struct.pack(format_, *lb))
        rb = struct.unpack(format_, struct.pack(format_, *rb))
        max_diff = max(max_diff, max(abs(a - b) for a, b in zip(lb, rb)))
        instances += len(lb) // 12
    print(f"DRESSING_COMPARE {staged.name} nodes/materials=equal buffers={len(left_buffers)} instances={instances} max_float32_delta={max_diff:.9g}")
    return max_diff <= 1.1e-6


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("staging", type=Path)
    parser.add_argument("--project", default=Path.cwd(), type=Path)
    args = parser.parse_args()
    try:
        results = [compare(args.project / BASE / name, args.staging / BASE / name) for name in SCENES]
        sys.exit(int(not all(results)))
    except (OSError, ValueError, KeyError) as error:
        print(error, file=sys.stderr)
        sys.exit(2)
