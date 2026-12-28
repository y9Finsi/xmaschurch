#!/usr/bin/env python3
"""Publish only the repaired young_tea sleeves to the live registered atlas.

Starts with the original 335x658 authored cel and may regenerate three dependent
layer crops, their normals/hull fields and the authored material mask. Never
rewrites the original paint or the common tableau atlas library. Does not launch
the editor or reimport; do that separately after any guarded renderer exits.
"""
from pathlib import Path
import argparse
import json
import re
import sys
import numpy as np
from PIL import Image
import build_tableau_live as tableau

sys.path.insert(0,str(tableau.F.ROOT/"tools"))
from pack_character_rig import (PAD, ALPHA_FLOOR, build_sdf_field)

ROOT=tableau.F.ROOT
BASE=tableau.OUT
DEST=BASE/"young_tea"
PALETTE_SRC=BASE/"packed"/"manifest.json"
parts=("legs","torso","arm_left","arm_right","head","eyes","hair")


def write(path: Path, data: bytes):
    if not path.exists() or path.read_bytes()!=data:
        path.write_bytes(data)


def repack(source: Path, atlas_manifest: dict, rig: str) -> str:
    tex=tableau.F.res(source)
    entry=atlas_manifest["layers"][tex]
    rgba=np.array(Image.open(source).convert("RGBA"))
    rgba[rgba[...,3]<=ALPHA_FLOOR]=0
    h,w=rgba.shape[:2]
    ys,xs=np.where(rgba[...,3]>0)
    x0=max(0,int(xs.min())-PAD)//2*2
    y0=max(0,int(ys.min())-PAD)//2*2
    x1=min(w,((int(xs.max())+PAD+2)//2)*2)
    y1=min(h,((int(ys.max())+PAD+2)//2)*2)
    target=ROOT/entry["packed"].removeprefix("res://")
    Image.fromarray(rgba[y0:y1,x0:x1]).save(target,optimize=True)
    pack_normal=ROOT/entry["normal_packed"].removeprefix("res://")
    normal=source.with_name(source.stem+"_n.png")
    Image.open(normal).crop((x0,y0,x1,y1)).save(pack_normal,optimize=True)
    rect=[x0,y0,x1-x0,y1-y0]
    entry.update({"content_offset":rect[:2],"content_size":rect[2:],"pixel_bbox":rect})
    if tex in atlas_manifest["fields"]:
        field=atlas_manifest["fields"][tex]
        field["bounds"]=rect
        build_sdf_field(rgba[y0:y1,x0:x1,3],ROOT/field["field_path"].removeprefix("res://"))
    pattern=r'(^texture_path = "'+re.escape(tex)+r'".*?^content_offset = )Vector2\([^\n]*\)(\ncontent_size = )Vector2\([^\n]*\)'
    def replace(m):
        return f"{m[1]}Vector2({x0}, {y0}){m[2]}Vector2({x1-x0}, {y1-y0})"
    rig, count = re.subn(pattern,replace,rig,flags=re.M|re.S)
    assert count==1,tex
    return rig


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("preview",type=Path)
    args=parser.parse_args()
    args.preview.mkdir(parents=True,exist_ok=True)
    _,registration=tableau.run("young_tea",args.preview,detached=True)
    draft=args.preview/"author_slices"/"young_tea"/"sliced"
    manifest=json.loads(PALETTE_SRC.read_text())
    rig_path=DEST/"young_tea.rig.tres"
    rig=rig_path.read_text()
    for part in parts:
        source=DEST/"sliced"/f"{part}.png"
        normal=DEST/"sliced"/f"{part}_n.png"
        changed=(source.read_bytes()!=(draft/source.name).read_bytes() or
                 normal.read_bytes()!=(draft/normal.name).read_bytes())
        if not changed:
            continue
        write(source,(draft/source.name).read_bytes())
        write(normal,(draft/normal.name).read_bytes())
        rig=repack(source,manifest,rig)
        print("Repacked native pixels:",part)
    rig_path.write_text(rig)
    write(DEST/"sliced"/"surface_masks.png",(draft/"surface_masks.png").read_bytes())
    registered_path=BASE/"registration.json"
    records=json.loads(registered_path.read_text())
    records["young_tea"]=registration
    registered_path.write_text(json.dumps(records,indent=2)+"\n")
    # Keep shared pack bounds correct for later rebuilds. Only these entries
    # differ; the common library itself continues to serve the unmodified cels.
    PALETTE_SRC.write_text(json.dumps(manifest,indent=2))
    fields={key:value for key,value in manifest["fields"].items()
            if key.startswith("res://assets/dream3/tableau_live/young_tea/sliced/")}
    field_path="res://assets/dream3/tableau_live/young_tea/young_tea_fields.res"
    (args.preview/"fields_manifest.json").write_text(json.dumps({"fields_out":field_path,"fields":fields}))
    local_profile=DEST/"live.tres"
    line=local_profile.read_text().replace('res://assets/dream3/tableau_live/tableau_fields.res',field_path)
    local_profile.write_text(line)
    print("Build one relief library from",args.preview/"fields_manifest.json")


if __name__=="__main__":
    main()
