#!/usr/bin/env python3
"""Deduplicate Godot material_basis_audit JSONL across campaign snapshots."""
from collections import Counter, defaultdict
from pathlib import Path
import argparse
import csv
import json
import re

RASTER = {".png", ".jpg", ".jpeg", ".webp", ".svg", ".tga", ".exr", ".hdr", ".bmp", ".dds", ".ktx", ".tif", ".tiff"}


def save(path, heading, rows):
    with path.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f, delimiter=";")
        w.writerow(heading)
        w.writerows(rows)


def combine(value):
    return ", ".join(sorted(str(x) for x in value if x))


def data_record():
    return dict(dim=set(), slots=set(), nodes=set(), visible_nodes=set(), visible=set(), referenced=set(),
                deps=set(), normal=set(), classification=set(), material_uses=set())


def gather(source, out):
    tex, shader = defaultdict(data_record), defaultdict(data_record)
    phase_stats = {}
    flags = defaultdict(set)
    for path in sorted(source.glob("*.jsonl")):
        scene = path.stem
        rows = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
        if not any(r["t"] == "environment" for r in rows):
            raise ValueError(f"Incomplete Godot snapshot: {path.name}")
        mats, textures, meshes = (
            {r["id"]: r for r in rows if r["t"] == kind} for kind in ("mat", "texture", "mesh"))
        visible_surfaces, drawn = set(), set()

        def add_texture(id_, prop, slot, node, vis):
            if not id_ or id_ not in textures:
                return
            src = textures[id_]
            asset = src["p"]
            if not asset.startswith(("res://", "uid://")):
                asset = f'[generated {src["class"]}] {prop} {slot}'
            d = tex[asset]
            d["classification"].add(src["class"])
            d["dim"].add(f'{src["width"]}×{src["height"]}')
            d["slots"].add(slot)
            d["nodes"].add(node)
            d["referenced"].add(scene)
            if vis:
                d["visible"].add(scene)
                d["visible_nodes"].add(node)
                drawn.add(asset)

        def add_material(id_, node, vis, basis=None, seen=None):
            if not id_ or id_ not in mats:
                return
            if seen is None:
                seen = set()
            if id_ in seen:
                return
            seen.add(id_)
            m = mats[id_]
            sh = m.get("shader")
            normal = str(m.get("normal_slot", ""))
            albedo = str(m.get("albedo_slot", ""))
            roughness = str(m.get("roughness_slot", ""))
            ao = str(m.get("ao_slot", ""))
            prop = sh or m["p"]
            if not prop.startswith(("res://", "uid://")):
                prop = m.get("name") or m["class"]
            if sh:
                d = shader[sh]
                d["nodes"].add(node)
                d["material_uses"].add(m["p"] if m["p"].startswith("res://") else node)
                d["normal"].add("yes" if m.get("normal_writes", m.get("has_normal_map")) else "no")
                d["classification"].add("unshaded" if m.get("unshaded") else "lit/effect")
                d["referenced"].add(scene)
                if vis:
                    d["visible"].add(scene)
                    d["visible_nodes"].add(node)
            for slot, tid in m.get("textures", {}).items():
                key = {}
                if slot == normal:
                    key[slot] = "normal" if m.get("normal") else "normal-disabled"
                elif slot in (albedo, roughness, ao):
                    key[slot] = {albedo: "albedo", roughness: "roughness", ao: "ao"}[slot]
                add_texture(tid, prop, key.get(slot, slot), node, vis)
            if vis and basis and basis.get("v") and m.get("normal") and m.get("textures", {}).get(normal) and not m.get("tri"):
                v = basis["v"]
                for label, condition in (
                    ("active_uv_normal_without_uv", basis.get("uv") != v),
                    ("active_uv_normal_without_tangents", basis.get("tg") != v),
                    ("active_uv_normal_bad_tangents", basis.get("bad_tg", 0) > 0),
                    ("active_uv_normal_degenerate_uv", basis.get("degenerate_uv", 0) > 0),
                ):
                    if condition:
                        flags[(label, node, prop)].add(scene)
            add_material(m.get("next"), node, vis, basis, seen)

        for r in rows:
            node = re.sub(r"/@([^@/]+)@\d+", r"/@\1", r["p"]) if "p" in r else ""
            if r["t"] == "deps":
                p = r["p"]
                if Path(p.split("::")[0]).suffix.lower() in RASTER:
                    tex[p]["deps"].add(scene)
                    if not r["exists"]:
                        flags[("dependency_missing", p, "")].add(scene)
            elif r["t"] == "instance":
                vis = r["vis"]
                mesh = meshes.get(r["mesh"], {})
                for i, mid in enumerate(r["mats"]):
                    basis = mesh.get("surfs", [])
                    basis = basis[i] if i < len(basis) else None
                    slot = f"{node} slot {i}"
                    if vis:
                        visible_surfaces.add(slot)
                    add_material(mid, slot, vis, basis)
                add_material(r.get("overlay"), node + " overlay", vis)
            elif r["t"] in ("effect", "other"):
                vis = r.get("vis", False)
                add_material(r.get("mat"), node, vis)
                add_material(r.get("overlay"), node + " overlay", vis)
                add_material(r.get("sky"), node + " sky", vis)
                add_texture(r.get("texture"), node, "sprite/ui", node, vis)
        phase_stats[scene] = {"visible_bindings": len(visible_surfaces), "visible_textures": len(drawn),
                              "geometry_rows": sum(r["t"] == "instance" for r in rows),
                              "effect_rows": sum(r["t"] == "effect" and r.get("vis") for r in rows)}

    out.mkdir(parents=True, exist_ok=True)
    save(out / "textures.csv", ["texture", "type", "dimensions", "bindings", "visible_bindings", "visible_snapshots",
                              "bound_snapshots", "dependency_snapshots", "roles", "example_uses"],
         ((p, combine(d["classification"]), combine(d["dim"]), len(d["nodes"]), len(d["visible_nodes"]),
           combine(d["visible"]), combine(d["referenced"]), combine(d["deps"]), combine(d["slots"]),
           combine(sorted(d["nodes"])[:4])) for p, d in sorted(tex.items())))
    save(out / "shaders.csv", ["shader", "mode", "normal_write", "bindings", "visible_snapshots", "bound_snapshots", "example_uses"],
         ((p, combine(d["classification"]), combine(d["normal"]), len(d["nodes"]), combine(d["visible"]),
           combine(d["referenced"]), combine(sorted(d["nodes"])[:4])) for p, d in sorted(shader.items())))
    save(out / "review_flags.csv", ["check", "path", "material", "snapshots"],
         ((kind, p, m, combine(scenes)) for (kind, p, m), scenes in sorted(flags.items())))
    result = {"snapshots": phase_stats, "texture_rows": len(tex), "shader_rows": len(shader),
              "visible_textures": sum(bool(x["visible"]) for x in tex.values()),
              "visible_shaders": sum(bool(x["visible"]) for x in shader.values()),
              "flag_counts": Counter(k[0] for k in flags)}
    (out / "summary.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("source", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    gather(args.source, args.output)
