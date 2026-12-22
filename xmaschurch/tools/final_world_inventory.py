#!/usr/bin/env python3
"""Consolidate final_world_inventory.tscn UTF-8 JSONL into two full CSV registers.

Usage: final_world_inventory.py <output dir> <name.jsonl> [name2.jsonl ...]
Each source file is one real closure/phase. No per-process object IDs are
compared across phases. Dynamic paths still identify their runtime node.
"""
import csv
from collections import Counter
import json
from pathlib import Path
import sys
import re
import unicodedata

out, files = Path(sys.argv[1]), list(map(Path, sys.argv[2:]))
out.mkdir(parents=True,exist_ok=True)
surfaces, other, pairs, deps, settings, errors, physical = {}, {}, set(), {}, {}, {}, set()
stable_path = re.compile(r"^/root/[^/]+/")
# A repeated scene path denotes the local runtime owner, not its source asset.
def path(rel):
    return stable_path.sub("",rel)

def choice(p, name, shader, source, role, normal, color, unshaded, translucent, vert):
    if role != "surface" and not normal:
        return "purposeful overlay or next pass"
    if normal:
        return "bound eligible relief"
    if not p:
        return "no explicit surface material"
    low=(p+" "+name+" "+shader+" "+source).casefold()
    if translucent or any(x in low for x in ("chapel_glass","particle","shadowplane","frostedpane","invisible","lamp_glass","half-lit parchment")):
        return "alpha, glass, diffuser, mask or effect; preserve"
    if unshaded or any(x in low for x in ("water_layer","ground_fog","snow_layer","rune","horizon","poster","candleflame")):
        return "unlit or FX; preserve"
    if any(x in low for x in ("aged_paper","paper_old","clockface","clock_01","printing","recessed paper","newspaper","gls_sign","bakery","cola can","painted_landscape")):
        return "printed graphic or quiet flat paper; preserve"
    if any(x in low for x in ("old_ceramic","old_grout","wash_surface","wash_wall","shower-riser","shower.glb")):
        return "modeled tile joints or baked wet-room texture, no matching source relief"
    if not color:
        return ("authored vertex palette or distant silhouette; preserve" if vert
                else "solid palette/geometry, no authored color map")
    return "authored color-only atlas or scan; no verified UV-matched data map"

for file in sorted(files):
    rows=[json.loads(s) for s in file.open(encoding="utf-8")]
    if not rows or rows[-1]["t"]!="environment":
        raise SystemExit(f"Incomplete engine inventory: {file}")
    environment=rows[-1]
    settings[file.stem]={"day":environment["day"],"phase":environment["phase"]}
    idx={kind:{r["id"]:r for r in rows if r["t"]==kind}
         for kind in ("mat","mat_spec","mesh","texture","texture_spec")}
    def data(texture):
        if not texture: return {}
        return idx["texture"][texture] | idx["texture_spec"].get(texture,{})
    def texture_label(t):
        if not t: return ""
        return t["p"] if t["p"].startswith("res://") else f'<runtime {t["class"]} {t["name"]} {t["width"]}x{t["height"]}>'
    for r in rows:
        kind=r["t"]
        if kind=="deps":
            existing=deps.setdefault(r["p"],set())
            existing.update(r["children"])
            if not r["exists"]:
                errors[r["p"]]=["Godot reported missing dependency"]
            continue
        if not r.get("vis"):
            continue
        name=path(r["p"])
        if kind=="other":
            k=(name,r["class"],texture_label(data(r.get("texture"))))
            other.setdefault(k,set()).add(file.stem)
            continue
        if kind!="instance" or not r["count"]: continue
        z=idx["mesh"][r["mesh"]]
        p=z["p"] if z["p"].startswith("res://") else f'<runtime {z["class"]}>'
        scene=r["scene"]
        for i,basis in enumerate(z["surfs"]):
            mset=[]
            def chain(mid,role,seen):
                if mid and mid in seen: return
                mm=idx["mat"].get(mid,{})
                info=idx["mat_spec"].get(mid,{})
                mset.append((mm,info,role))
                if mm.get("next"):
                    chain(mm["next"],role+" → next pass",(seen|{mid}))
            chain(r["mats"][i],"surface",set())
            if r["overlay"]: chain(r["overlay"],"overlay",set())
            for m,info,role in mset:
                shader=m.get("shader","")
                material=m.get("p","")
                texture_map={s: data(v) for s,v in m.get("textures",{}).items()}
                src={s:texture_label(v) for s,v in texture_map.items()}
                normalized_roles=set(info.get("direct_normal_samplers",[]))
                if m.get("normal"): normalized_roles.add(str(m.get("normal_slot",4)))
                if m.get("has_normal_map"): normalized_roles.update(s for s,h in m["uniforms"].items() if "hint_normal" in h)
                normal=sorted({src[s] for s in normalized_roles if src.get(s)})
                color=sorted({src[s] for s in src if src[s] and
                    (s==str(m.get("albedo_slot",-1)) or "source_color" in m.get("uniforms",{}).get(s,""))})
                projection=info.get("projection","triplanar" if m.get("tri") else "uv")
                mpath=material if material.startswith("res://") else (f'<runtime {m.get("class","")}> {m.get("name","")}'.strip() if m else "")
                issue=[]
                if not m: issue+=["missing material"]
                if any(not src.get(s) for s in normalized_roles): issue+=["missing enabled normal"]
                if basis.get("v") and not m.get("unshaded") and (basis.get("bad_n") or basis.get("n")!=basis["v"]): issue+=["invalid lighting normals"]
                need_tangents=normal and projection in ("uv","uv_atlas_and_local_plane")
                if need_tangents and (basis.get("bad_tg") or basis.get("tg")!=basis.get("v")): issue+=["invalid required tangent basis"]
                if normal and basis.get("degenerate_uv") and projection=="uv":
                    issue+=[f'{basis["degenerate_uv"]} zero-area UV triangle(s)']
                if normal and any(not texture_map[s].get("mips") for s in normalized_roles if src.get(s)
                                  and src[s].startswith("res://") and "::" not in src[s]):
                    issue+=["normal mip flag not found"]
                if need_tangents and basis.get("back"): issue +=[f'{basis["back"]} backward-normal triangle(s)']
                text=choice(mpath,m.get("name",""),shader,p,role,normal,color,m.get("unshaded"),m.get("transparency"),m.get("vertex_color"))
                if issue: errors[(name,i,role)]=issue
                all_textures=tuple(sorted((k,v) for k,v in src.items() if v))
                key=(name,i,role,p,mpath,shader,all_textures)
                pairs.add((p if not p.startswith("<runtime") else name,i,role,
                           mpath,shader,all_textures,projection))
                entry=surfaces.setdefault(key,dict(node=name,scene=scene,mesh=p,mesh_name=z.get("name",""),
                    surface=i,pass_kind=role,material=mpath,shader=shader,projection=projection,
                    albedo=" | ".join(color),normal=" | ".join(normal),
                    texture_slots=json.dumps(dict(all_textures),ensure_ascii=False,separators=(",",":")),
                    triangle_count=basis.get("tri",0),vertices=basis.get("v",0),uv=basis.get("uv",0),
                    tangents=basis.get("tg",0),degenerate_uv=basis.get("degenerate_uv",0),
                    back_normals=basis.get("back",0),bad_tangents=basis.get("bad_tg",0),
                    instances=0,states=set(),decision=text,flag=" | ".join(issue)))
                entry["instances"]=max(entry["instances"],r["count"])
                entry["states"].add(file.stem)

def dump_csv(table, filename):
    if not table: return
    with (out/filename).open("w",encoding="utf-8",newline="") as f:
        writer=csv.DictWriter(f,fieldnames=list(table[0]))
        writer.writeheader(); writer.writerows(table)

a=sorted(surfaces.values(),key=lambda x:(x["node"],x["surface"],x["pass_kind"],x["material"]))
for x in a: x["states"]=" | ".join(sorted(x["states"]))
dump_csv(a,"surface_inventory.csv")
dump_csv([dict(node=x,kind=y,texture=z,states=" | ".join(sorted(v))) for (x,y,z),v in sorted(other.items())],
         "billboards_particles_labels.csv")
report=dict(visible_nodes=len({x["node"] for x in a}),rows=len(a),surface_material_pairs=len(pairs),
            normal_bound_rows=sum(bool(x["normal"]) for x in a),unique_mesh_paths=len({x["mesh"] for x in a if x["mesh"].startswith("res://")}),
            exact_texture_paths=len({j for x in a for j in json.loads(x["texture_slots"]).values() if j.startswith("res://")}),
            dependency_resources=len(deps),states=settings,decision_counts=dict(Counter(x["decision"] for x in a)),
            findings=[dict(node=str(k),flags=v) for k,v in errors.items()])
(out/"inventory_summary.json").write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n")
print(json.dumps(report,ensure_ascii=False,indent=2))
