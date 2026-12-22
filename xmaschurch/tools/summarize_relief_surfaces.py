#!/usr/bin/env python3
"""Summarize current, visible-in-tree 3D surface bindings, not file existence.

Input is material_basis_audit.gd JSONL snapshots. Usage:
  python3 tools/summarize_relief_surfaces.py RAW_DIRECTORY OUTPUT_DIRECTORY
"""
import argparse
from collections import Counter, defaultdict
import csv
import json
from pathlib import Path
import re


BASIS_FLAGS = ("bad_n", "bad_tg", "bad_uv", "bad_index", "degenerate_tri", "degenerate_uv", "back", "side")
GENERATED = re.compile(r"/@([^@/]+)@\d+")


def path_key(s, name):
    s = s.removeprefix("/root/").removeprefix("MaterialBasisAudit/")
    first, sep, rest = s.partition("/")
    if first == "QAExtraScene":
        # Give direct scene fixtures the same root as production handoffs.
        for prefix, alias in (("dream1", "Dream1"), ("dream2", "Dream2"), ("dream3", "Dream3")):
            if name.startswith(prefix):
                s = alias + sep + rest
                break
    return GENERATED.sub(r"/@\1", s)


def explicit_path(o, fallback=""):
    p = o.get("p", "")
    return p if p.startswith("res://") else o.get("name") or fallback


def snapshot(path):
    rows = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
    if not rows or rows[-1]["t"] != "environment":
        raise ValueError(f"Incomplete snapshot: {path}")
    idx = {t: {r["id"]: r for r in rows if r["t"] == t} for t in ("mesh", "mat", "texture")}

    def maps(mat, tid, label, depth=0):
        if tid not in idx["mat"] or depth > 8:
            return
        source = idx["mat"][tid]
        for slot, asset_id in source.get("textures", {}).items():
            if asset_id in idx["texture"]:
                tex = idx["texture"][asset_id]
                name = explicit_path(tex, f'<{tex["class"]} {tex["width"]}×{tex["height"]}>')
                mat.append(f"{label}{slot}={name}")
        maps(mat, source.get("next"), label + "pass/", depth + 1)

    for r in rows:
        if r["t"] != "instance" or not r["vis"] or r["count"] <= 0 or r["mesh"] not in idx["mesh"]:
            continue
        mesh = idx["mesh"][r["mesh"]]
        for i, mid in enumerate(r["mats"]):
            if i >= len(mesh["surfs"]):
                continue
            basis = mesh["surfs"][i]
            m = idx["mat"].get(mid, {})
            normal_slot = str(m.get("normal_slot", ""))
            normal_on = m.get("normal") and m.get("textures", {}).get(normal_slot) in idx["texture"]
            if m.get("unshaded"):
                mode = "unshaded"
            elif m.get("has_normal_map"):
                mode = "shader-normal-map"
            elif m.get("normal_writes"):
                mode = "shader-normal-write"
            elif normal_on:
                mode = "base-triplanar" if m.get("tri") else "base-uv"
            else:
                mode = "no-explicit-normal"
            basis_issues = []
            v = basis.get("v", 0)
            if mode == "base-uv":
                if basis.get("tg", 0) != v:
                    basis_issues.append("required-missing-tangents")
                if basis.get("uv", 0) != v:
                    basis_issues.append("required-incomplete-uv")
                if basis.get("n", 0) != v:
                    basis_issues.append("required-missing-vertex-normals")
            # A custom shader writer can implement its own TBN. Missing mesh
            # tangents are not automatically defective in that shader class.
            basis_issues += [f"{key}:{basis[key]}" for key in BASIS_FLAGS if basis.get(key)]
            tex = []
            maps(tex, mid, "")
            maps(tex, r.get("overlay"), "overlay/")
            mat_name = explicit_path(m, m.get("class", "<engine default>"))
            fields = (
                r["scene"], path_key(r["p"], path.stem), i, explicit_path(mesh, mesh["class"]), v,
                basis.get("n", 0), basis.get("tg", 0), basis.get("uv", 0), basis.get("tri", 0),
                mat_name, m.get("shader", ""), mode, r.get("neg_scale", False),
                "; ".join(sorted(set(tex))), "; ".join(basis_issues),
            )
            yield fields, r["count"], basis_issues, mode


def gather(source, output):
    output.mkdir(parents=True, exist_ok=True)
    global_ = defaultdict(Counter)
    by_state = {}
    for path in sorted(source.glob("*.jsonl")):
        if path.stem in {"dream1_stage4", "dream1_stage5", "dream1_stage6"}:
            continue  # The debug_start protocol only accepts 0..3.
        modes, stats = Counter(), Counter()
        for fields, count, flags, mode in snapshot(path):
            modes[mode] += 1
            global_[fields][path.stem] += count
            stats.update(k.split(":")[0] for k in flags)
        by_state[path.stem] = {"surface_observations": sum(modes.values()),
                               "basis_modes": dict(sorted(modes.items())),
                               "basis_flags": dict(sorted(stats.items()))}
    headers = ["origin_scene", "node_group", "surface", "mesh", "vertices", "normals", "tangents",
               "uv_vertices", "base_triangles", "material", "shader", "normal_mode",
               "negative_node_scale", "texture_slots", "basis_flags", "visible_instances_by_sample"]
    with (output / "visible_surfaces.csv").open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f, delimiter=";")
        w.writerow(headers)
        for fields, states in sorted(global_.items()):
            w.writerow((*fields, ", ".join(f"{s}={n}" for s, n in sorted(states.items()))))
    summary = {"snapshots": by_state, "surface_groups": len(global_),
               "groups_with_basis_flags": sum(1 for fields in global_ if fields[-1]),
               "uv_normal_groups_with_any_geometry_flag": sum(1 for fields in global_
                                                               if fields[11] == "base-uv" and fields[-1]),
               "uv_normal_groups_with_required_basis_fault": sum(1 for fields in global_ if fields[11] == "base-uv"
                                                                   and any(f in fields[-1] for f in (
                                                                       "required-", "bad_n:", "bad_tg:",
                                                                       "bad_uv:", "degenerate_uv:")))}
    (output / "surface_summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps({k: v for k, v in summary.items() if k != "snapshots"}))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    gather(args.source, args.output)
