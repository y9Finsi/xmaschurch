#!/usr/bin/env python3
"""Cut alternate parish cels without repainting original artwork."""
from pathlib import Path
import json
import numpy as np
from PIL import Image, ImageFilter
from build_parish_rigs import ROOT, OUT, vec, relative
from pack_character_rig import write_import_preset

VARIANTS=OUT/"variants"
ART=ROOT/"assets/characters/parishioners"
# head/collar, hip/hem, shoulders, sleeve boundaries, hair/cap bottom
REAR={
 "guest_scarf": ("day0_silhouette",.18,.53,.26,.26,.74,.15),
 "guest_woman": ("day1_01_oldwoman",.24,.78,.28,.28,.72,.24),
 "guest_cap": ("day1_02_man",.15,.58,.23,.33,.79,.095),
 "guest_jacket": ("day1_03_boy",.15,.44,.22,.28,.71,.12),
 "guest_braid": ("day1_04_woman",.20,.57,.23,.32,.72,.20),
 "young_stand": ("day1_05_knows",.16,.48,.22,.40,.82,.105),
 "guest_man": ("day1_06_silent",.245,.84,.285,.28,.72,.25),
}

def normal_fields(pix):
    a=pix[...,3].astype(float)/255.
    l=pix[...,:3].astype(float)@np.array([.22,.65,.13])/255.
    def blur(a,r):
        return np.asarray(Image.fromarray(np.uint8(np.clip(a,0,1)*255)).filter(ImageFilter.GaussianBlur(r)),dtype=float)/255.
    hull=blur(a,max(2,pix.shape[0]*.026))
    pigment=blur(l*a,max(1,pix.shape[0]*.004))
    dy,dx=np.gradient(hull*.75+pigment*.25)
    n=np.stack((-dx*14,dy*14,np.ones_like(a)),2)
    n/=np.linalg.norm(n,axis=2,keepdims=True)
    normal=Image.fromarray(np.uint8((n*.5+.5)*255))
    field=Image.fromarray(np.uint8(np.stack((np.clip(.5+(pigment-blur(pigment,max(2,pix.shape[0]*.024)))*.75,0,1),(1-hull)*a*.6,pigment*.35),2)*255))
    return normal,field

def build(key,source,neck,hip,shoulder,left,right,cap,distorted=False,flip=False):
    ref=Image.open(source).convert("RGBA")
    if distorted or key.startswith("guest_spirit"):ref=ref.resize((256,384),Image.Resampling.NEAREST)
    if flip:ref=ref.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    pix=np.asarray(ref); h,w=pix.shape[:2]; x0,y0,x1,y1=ref.getbbox()
    yy,xx=np.mgrid[:h,:w]; x=(xx-x0)/(x1-x0); y=(yy-y0)/(y1-y0); a=pix[...,3]>0
    pieces={"legs":y>=hip,"torso":(y<hip)&(y>=neck),"arm_left":(x<left)&(y>=shoulder)&(y<min(hip,.52)),
            "arm_right":(x>right)&(y>=shoulder)&(y<min(hip,.52)),"head":y<neck,"hair":y<min(cap,neck*.82)}
    if key=="guest_cap_rear":pieces["cane"]=(x<.13)&(y>.52)
    if distorted:
        pieces={"legs":y>=.78,"torso":y<.78,"arm_right":(x>.65)&(y>.32)&(y<.92),
                "arm_left":(x<.24)&(y>.39)&(y<.76),"head":(y<.25)|((x>.48)&(y<.34)),
                "hair":(y<.13)&(x>.55)}
    order=[p for p in ("legs","torso","arm_left","arm_right","cane","head","hair") if p in pieces]
    owner=np.zeros((h,w),np.uint8)
    for i,p in enumerate(order):owner[pieces[p]]=i
    order=[p for i,p in enumerate(order) if np.count_nonzero(a&(owner==i))>3]
    assert "head" in order and "torso" in order, (key,order)
    owner[:]=0
    for i,p in enumerate(order):owner[pieces[p]]=i
    out=VARIANTS/key;out.mkdir(parents=True,exist_ok=True)
    ref.save(out/"drawing.png");normal,field=normal_fields(pix)
    normal.save(out/"normal.png");field.save(out/"paper_field.png")
    write_import_preset(out/"normal.png",2,1,False,True)
    write_import_preset(out/"paper_field.png",0,0,False,True)
    write_import_preset(out/"drawing.png",2,0,True,True)
    reg=lambda x,y:(x0+x*(x1-x0),y0+y*(y1-y0))
    feet=reg(.5,1.)
    pivots={"legs":feet,"torso":reg(.5,hip),"arm_left":reg(left,shoulder),"arm_right":reg(right,shoulder),
      "head":reg(.67 if distorted else .5,neck),"hair":reg(.67 if distorted else .5,cap*.75),"cane":feet}
    parent={"legs":"","torso":"legs","cane":"legs","head":"torso","arm_left":"torso","arm_right":"torso","hair":"head"}
    head=[f'[gd_resource type="Resource" script_class="SpriteRigDef" load_steps={len(order)+3} format=3]',
      '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]',
      '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]']
    composite=Image.new("RGBA",ref.size)
    for i,p in enumerate(order):
        layer=np.zeros_like(pix);visible=(owner==i)
        m=Image.fromarray(np.uint8(visible&a)*255)
        under=(np.asarray(m.filter(ImageFilter.MaxFilter(9)))>0)&(owner>i)&(pix[...,3]==255)
        layer[under]=pix[under];layer[visible]=pix[visible];layer[layer[...,3]==0]=0
        li=Image.fromarray(layer);li.save(out/f"{p}.png");composite.alpha_composite(li)
        head += ["",f'[sub_resource type="Resource" id="{p}"]','script = ExtResource("2")',f'key = "{p}"',
           f'parent = "{parent[p]}"',f'pivot = {vec(*pivots[p])}',f'z_index = {i}',f'depth = {.7 if p=="hair" else .3}',
           'parallax = Vector2(0,0)',f'texture_path = "{relative(out/f"{p}.png")}"',
           f'normal_path = "{relative(out/"normal.png")}"']
    comp=np.asarray(composite);assert np.array_equal(comp[...,3],pix[...,3]);assert np.array_equal(comp[a],pix[a])
    hair=a&np.isin(owner,[order.index(p) for p in ["hair"] if p in order]);cloth=a&~hair
    Image.fromarray(np.uint8(np.stack((np.zeros_like(a),np.zeros_like(a),cloth,hair),2))*255).save(out/"surface_masks.png")
    write_import_preset(out/"surface_masks.png",0,0,False,True)
    refs=", ".join(f'SubResource("{p}")' for p in order)
    head += ["","[resource]",'script = ExtResource("1")',f'id = "parish_{key}"',f'display_name = "{key}"',
      f'canvas_size = Vector2i({w}, {h})',f'feet_pivot = {vec(*feet)}',f'ground_pivot = {vec(*feet)}',
      f'reference_texture = "{relative(out/"drawing.png")}"',f'composite_normal = "{relative(out/"normal.png")}"',
      f'layers = Array[ExtResource("2")]([{refs}])',f'metadata/texels_per_m = {float(h):.6f}',""]
    (out/f"{key}.rig.tres").write_text("\n".join(head))
    print(key,len(order),"layers exact source")
    return {"pose":key,"source":relative(source),"layers":order,"visible_rgba_exact":True}

if __name__=="__main__":
    report=[build(key+"_rear",ART/id/"back.png",*vals) for key,(id,*vals) in REAR.items()]
    report.append(build("guest_man_distorted",ART/"day1_06_silent"/"expressions"/"distorted_close.png",.31,.78,.33,.24,.63,.13,True))
    for flipped in (False,True):
        report.append(build("guest_spirit_flip" if flipped else "guest_spirit",ART/"day0_silhouette"/"base.png",.28,.75,.30,.28,.72,.15,False,flipped))
    (VARIANTS/"registration.json").write_text(json.dumps(report,indent=2))
