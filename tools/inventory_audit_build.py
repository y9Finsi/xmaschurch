#!/usr/bin/env python3
"""List required audited project resources absent from Git HEAD or the index."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

BAKES = (
    "scenes/environment/static_world/chapel_dressing_baked.tscn",
    "scenes/environment/static_world/winter_yard_baked.tscn",
    "scenes/environment/static_world/chapel_dressing_baked.gd",
    "scenes/environment/static_world/winter_yard_baked.gd",
    "scenes/church/roof_timber_baked/roof_beam_a.res",
    "scenes/church/roof_timber_baked/roof_beam_b.res",
    "scenes/church/roof_timber_baked/roof_cross_footing.res",
    "scenes/church/roof_timber_baked/roof_gate_bar.res",
    "scenes/church/roof_timber_baked/roof_ladder.res",
    "scenes/church/roof_timber_baked/roof_supports.res",
    "scenes/yard/sauna_window_baked/sauna_window_rear_wall.res",
    "scenes/yard/sauna_window_baked/sauna_window_rear_collision.res",
    "scenes/yard/sauna_window_baked/sauna_window_tile0.res",
    "scenes/events/day_02/sauna_open_window.tscn",
    "scenes/dreams/dream_0/forest_ground_mesh.res",
    "scenes/dreams/dream_0/forest_ground_collision.res",
    "scenes/dreams/dream_0/forest_clearing.tscn",
    "scenes/dreams/red_room_authored.tscn",
    "export_presets.cfg",
)
AUTHORING = (
    "tools/bake_audited_geometry.gd",
    "tools/sauna_aperture_bake.gd",
    "tools/verify_audit_bake_scenes.py",
    "tools/verify_audit_bake_meshes.gd",
    "tools/verify_audit_pck.py",
    "tools/verify_audit_pack_resources.gd",
    "tools/inventory_audit_build.py",
    "docs/AUDIT_BAKE_EXPORT.md",
)


def git(*args):
    return subprocess.check_output(["git", *args]).decode()


def catalog(assets, prefix, head, index, must_exist):
    entries = []
    absent = []
    for name in sorted(assets):
        path = Path(name)
        if path.is_absolute() or ".." in path.parts:
            raise ValueError(f"Unexpected resource path {name}")
        if not path.is_file():
            if must_exist:
                raise FileNotFoundError(name)
            absent.append(name)
            continue
        for file in (path, Path(name + ".import"), Path(name + ".uid")):
            full_name = prefix + file.as_posix()
            if file.is_file() and (full_name not in head or full_name not in index):
                with file.open("rb") as stream:
                    digest = hashlib.file_digest(stream, "sha256").hexdigest()
                entries.append({
                    "path": file.as_posix(),
                    "bytes": file.stat().st_size,
                    "sha256": digest,
                    "git": "staged_addition" if full_name in index else "untracked",
                })
    if absent:
        # A packed runtime path with no source on disk must not be silently
        # described as a clean source checkout.
        raise FileNotFoundError(", ".join(absent))
    return sorted({x["path"]: x for x in entries}.values(), key=lambda x: x["path"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("packed_deps", type=Path, help="Manifest emitted by the archive-only runtime check")
    args = parser.parse_args()
    packed = {
        val.removeprefix("res://") for val in args.packed_deps.read_text().splitlines()
        if val.startswith("res://") and not val.startswith("res://.godot/")
    }
    prefix = git("rev-parse", "--show-prefix").strip()
    head = set(git("ls-tree", "-r", "-z", "--full-tree", "--name-only", "HEAD").split("\0"))
    index = set(git("ls-files", "-z", "--full-name", "--", ".").split("\0"))
    result = {
        "scope": "Static dependency closure of audited PCK roots, explicit bakes and the Windows preset; dynamic-only dependencies and unrelated workspace changes are not covered.",
        "head": git("rev-parse", "HEAD").strip(),
        "packed_closure_resources": len(packed),
        "runtime_or_preset_not_at_head": catalog(packed | set(BAKES), prefix, head, index, False),
        "authoring_or_verification_not_at_head": catalog(AUTHORING, prefix, head, index, True),
    }
    print(json.dumps(result, indent=2, ensure_ascii=False))
