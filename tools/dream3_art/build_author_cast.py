"""Build Dream 3 author-approved cutout rigs. Pillow + NumPy, no recoloring/repaint.
Blend masks and material maps are technical derivatives only. Source files stay intact.
Usage: python3 tools/dream3_art/build_author_cast.py --ingest; then rerun without --ingest.
Optional generated pose filenames may be supplied to --pose KEY=/path/to/pose.png.
"""
from pathlib import Path
from collections import defaultdict
import argparse
import hashlib
import json
import shutil

import numpy as np
from PIL import Image, ImageChops, ImageFilter, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "assets/dream3/characters"
SOURCES = DEST / "sources"
# role, asset, standing height, neck, shoulder/elbow/palm, lower-body split, grip/seat pins
SPECS = {
    "girl_home": ("1797903144625", .70, (.47,.29), (.65,.29,.65,.64,.59,.84), .61, {}),
    "girl_glass": ("1797902685553", 1.10, (.48,.22), (.66,.25,.72,.47,.56,.58), .60, {"eyes":(.48,.138), "star_grip":(.50,.48)}),
    "girl_glass_reach": (None, 1.10, (.47,.218), (.69,.252,.80,.384,.93,.258), .646, {"eyes":(.47,.144), "palm":(.916,.209), "star_grip":(.078,.593)}),
    "girl_vision_down": (None, 1.10, (.51,.218), (.81,.245,.88,.445,.91,.595), .635, {"eyes":(.47,.136)}),
    "girl_star": ("1797904613781", .83, (.493,.245), (.455,.288,.255,.217,.078,.153), .666, {"palm":(.072,.143), "support":(.57,.647)}),
    "father_stand": ("1797907136554", 1.73, (.434,.147), (.64,.23,.73,.422,.66,.558), .528, {"eyes":(.426,.091)}),
    "father_push": (None, 1.44, (.673,.207), (.536,.306,.610,.494,.856,.64), .49, {"palm":(.929,.625)}),
    "father_seat": (None, 1.18, (.440,.212), (.65,.294,.81,.476,.561,.544), .581, {"seat":(.52,.603)}),
    "father_carry": (None, 1.83, (.475,.164), (.65,.238,.891,.387,.802,.414), .50, {"support":(.742,.420), "frame":(.70,.324)}),
    "holiday_hold": (None, 1.83, (.312,.184), (.654,.178,.791,.147,.923,.117), .506, {"palm":(.911,.121), "support_arm":(.559,.365), "child_seat":(.555,.361), "brace_arm":(.599,.279), "child_back":(.596,.275), "frame":(.535,.342), "foot_root":(.291,1.)}),
    "swing_boy": (None, .89, (.50,.341), (.685,.365,.843,.495,.929,.374), .613, {"seat":(.502,.645), "back_contact":(.54,.574), "left_grip":(.069,.374), "right_grip":(.929,.374)}),
    "boy_ground": (None, .62, (.43,.428), (.27,.456,.332,.715,.535,.927), .67, {"hand":(.535,.927)}),
    "guest_woman": ("1797908053534", 1.58, (.55,.228), (.69,.302,.775,.482,.611,.519), .71, {}),
    "guest_cap": ("1797907486298", 1.75, (.417,.169), (.64,.229,.82,.406,.90,.525), .58, {"cane_tip":(.899,.999)}),
    "guest_scarf": ("1797906610703", 1.66, (.520,.197), (.614,.267,.68,.414,.45,.42), .565, {}),
    "guest_man": ("1797906626570", 1.70, (.523,.228), (.675,.274,.76,.448,.542,.516), .707, {}),
    "guest_jacket": ("1797906614339", 1.74, (.53,.186), (.63,.237,.648,.372,.65,.48), .48, {}),
    "guest_braid": ("1797906620668", 1.66, (.49,.181), (.661,.254,.695,.435,.54,.464), .514, {}),
}

def component(alpha, threshold=96):
    # Scanline connectivity retains narrow line art and grabs only the alpha of
    # the given drawing, not stray pixels outside the sprite.
    fg = np.asarray(alpha) > threshold
    last, parents, runs = [], {}, []
    serial = 0
    def find(x):
        while parents[x] != x:
            parents[x] = parents[parents[x]]
            x = parents[x]
        return x
    for y, row in enumerate(fg):
        ends = np.flatnonzero(np.diff(np.r_[False, row, False]))
        this, start = [], 0
        for l,r in zip(ends[::2], ends[1::2]):
            l,r=int(l),int(r)
            while start < len(last) and last[start][1] < l:
                start += 1
            j, ids = start, []
            while j < len(last) and last[j][0] <= r:
                ids.append(find(last[j][2]))
                j += 1
            if ids:
                idx = ids[0]
                for other in ids[1:]:
                    parents[other] = idx
            else:
                serial += 1
                idx = parents[serial] = serial
            this.append((l,r,idx))
            runs.append((y,l,r,idx))
        last = this
    comp = defaultdict(list)
    for y,l,r,idx in runs:
        comp[find(idx)].append((y,l,r))
    components = sorted(comp.values(), key=lambda a:-sum(r-l for y,l,r in a))
    mask = np.zeros_like(fg,dtype=np.uint8)
    # Preserve isolated authored trim, e.g. snow boot gap after an uneven anti-
    # aliased seam, but not background speckles. Detached art must be >0.25%.
    area = sum(r-l for _,l,r in components[0])
    for s in components:
        if sum(r-l for _,l,r in s) < max(150,area*.0025):break
        for y,l,r in s:mask[y,l:r] = 255
    return Image.fromarray(mask).filter(ImageFilter.MaxFilter(5))

def trim(src):
    im=Image.open(src).convert("RGBA")
    mask=component(im.getchannel("A"))
    im.putalpha(ImageChops.darker(mask,im.getchannel("A")))
    # Only technical alpha cleanup. Keep any pigment exactly as supplied.
    im=im.crop(im.getbbox())
    im.thumbnail((1024,1024),Image.Resampling.LANCZOS)
    plate=Image.new("RGBA",(im.width+12,im.height+12))
    plate.paste(im,(6,6))
    return plate

def blur(arr, radius):
    mono=Image.fromarray(np.uint8(np.clip(arr,0.,1.)*255))
    return np.asarray(mono.filter(ImageFilter.GaussianBlur(radius)),dtype=np.float32)/255.

def maps(im, path):
    rgba=np.asarray(im,dtype=np.float32)/255.
    red,green,blue,alpha=rgba.transpose(2,0,1)
    H,W=alpha.shape
    value=.23*red+.59*green+.18*blue
    pigment=(value>.115)&(alpha>.55)
    hair=(red>green*1.03)&(green>blue*1.13)&(np.arange(H)[:,None]/H<.34)&pigment
    shape=blur(alpha,3.1)
    local=blur(value*alpha,2.2)
    # Soft shallow normal relief. Black skin and eye lights remain flat;
    # only visibly painted material responds, not every luminance edge.
    signed=(.72*shape+.65*local+.50*blur(pigment,H*.008))
    dy,dx=np.gradient(signed)
    N=np.stack((-dx*3.1,dy*3.1,np.ones_like(dx)),axis=2)
    N/=np.linalg.norm(N,axis=2,keepdims=True)
    Image.fromarray(np.uint8((N*.5+.5)*255)).save(path/"normal.png")
    cavity=(blur(pigment,.9)-blur(pigment,H*.024)).clip(0.,1.)
    slope=np.clip((-.70*dx-.30*dy)*H*.030,-.40,.40)
    luster=blur(hair,H*.012)*hair
    field=np.stack((.5+.5*slope,cavity,luster*.7),axis=2)
    Image.fromarray(np.uint8(field*255)).save(path/"paper_field.png")

def build(src,key,spec):
    _, height, (nx,ny), (sx,sy,ex,ey,px,py), split, anchors=spec
    im=trim(src)
    out=DEST/key
    out.mkdir(exist_ok=True,parents=True)
    W,H=im.size; w,h=W-12,H-12
    X,Y=np.meshgrid((np.arange(W)-6)/w,(np.arange(H)-6)/h)
    def band(x1,y1,x2,y2,r):
        a,b=(X-x1)*w,(Y-y1)*h
        u,v=(x2-x1)*w,(y2-y1)*h
        t=np.clip((a*u+b*v)/max(.001,u*u+v*v),0.,1.)
        return (a-u*t)**2+(b-v*t)**2<(r*h)**2
    # Follow the actual neckline, keeping hair/eyes within one independently
    # pivoted layer. Exclude the reaching wrist from the head of the star pose.
    head=Y<(ny+.035-.058*np.clip(np.abs(X-nx)*1.9,0.,1.))
    if key=="girl_star":head &= X>.26
    arm=(band(sx,sy,ex,ey,.067)|band(ex,ey,px,py,.053)) & ~head
    if key=="girl_star":
        # Include every original fingertip in the reaching sleeve. Statically
        # splitting the thumb against the coat caused ghost fingers on release.
        arm |= (X<.266)&(Y<.33)
    if key=="holiday_hold":
        # Separate only the young girl's reaching sleeve/hand. The father's
        # two supporting arms, the toddler's torso/legs and her other hand
        # share an EXACT painted occlusion in the load-bearing trunk layer.
        # The polygon follows the elbow and the pink sleeve under the hair,
        # keeping every fingertip in one hinged part and not in the rest pose.
        head &= X<.408
        polygon=Image.new("L",(W,H))
        xy=[(.666,.169),(.699,.164),(.727,.157),(.758,.135),(.806,.101),(.929,.073),(1.02,.070),
            (1.02,.155),(.907,.167),(.805,.193),(.725,.222),(.657,.225),(.641,.208)]
        ImageDraw.Draw(polygon).polygon([(6+x*w,6+y*h) for x,y in xy],fill=255)
        pigments=np.asarray(im,dtype=np.int16)
        hair_hold=((X<.758)&(Y<.170)&(pigments[:,:,1]-pigments[:,:,2]>7)&(pigments[:,:,0]-pigments[:,:,1]>5))
        arm=(np.asarray(polygon)>0)&~head&~hair_hold
    if key=="guest_cap": # cane is planted; do not attach to animated sleeve
        arm &= X<.86
    legs=(Y>split)&~(arm|head)
    torso=~(legs|arm|head)
    masks={"legs":legs,"torso":torso,"head":head,"arm_right":arm}
    pivots={"legs":(.50,1.),"torso":(.52,split+.018),"head":(nx,ny),"arm_right":(sx,sy)}
    source_data=np.asarray(im)
    alpha=im.getchannel("A")
    out_alpha=np.asarray(alpha)
    restored=np.zeros((H,W),np.uint8)
    prefix="res://"+out.relative_to(ROOT).as_posix()+"/"
    ext_material="res://scenes/dreams/snow_road/memory_ink.tres"
    text='[gd_resource type="Resource" script_class="SpriteRigDef" load_steps=8 format=3]\n'
    text+='[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]\n'
    text+='[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]\n'
    text+=f'[ext_resource type="Resource" path="{ext_material}" id="3"]\n'
    def to_pixels(v):
        return (6+v[0]*w, 6+v[1]*h)
    def vec(x,y):
        return f"Vector2({x:.5f}, {y:.5f})"
    for z,(name,mask) in enumerate(masks.items()):
        margin=2*max(2,round(h*.008))+1
        if key=="holiday_hold" and name=="arm_right":margin=5
        padded=Image.fromarray(np.uint8(mask)*255).filter(ImageFilter.MaxFilter(margin))
        mask_alpha=np.minimum(out_alpha,np.asarray(padded))
        if key=="holiday_hold" and name=="arm_right":mask_alpha[hair_hold]=0
        lay=source_data.copy();lay[:,:,3]=mask_alpha;lay[mask_alpha==0,:3]=0
        restored=np.maximum(restored,mask_alpha)
        Image.fromarray(lay).save(out/(name+".png"))
        parent=("" if name=="legs" else "legs" if name=="torso" else "torso")
        text+=f'\n[sub_resource type="Resource" id="{name}"]\nscript = ExtResource("2")\nkey = "{name}"\nparent = "{parent}"\n'
        text+=f'pivot = {vec(*to_pixels(pivots[name]))}\nz_index = {z}\ndepth = {z*.05:.2f}\n'
        text+=f'texture_path = "{prefix}{name}.png"\nnormal_path = "{prefix}normal.png"\n'
    assert np.array_equal(restored,out_alpha), "Rest silhouette missing pixels"
    im.save(out/"drawing.png")
    maps(im,out)
    # Seat pivot is defined at the load-bearing hips, not at the soles.
    anchor=anchors.get("seat",anchors.get("foot_root",(.5,1.)))
    text+=f'\n[resource]\nscript = ExtResource("1")\nid = "{key}"\ndisplay_name = "Сон 3: {key}"\nmotion_profile = ExtResource("3")\n'
    text+=f'metadata/texels_per_m = {h/height:.5f}\ncanvas_size = Vector2i({W}, {H})\n'
    text+=f'feet_pivot = {vec(*to_pixels(anchor))}\nground_pivot = {vec(*to_pixels(anchor))}\n'
    text+=f'reference_texture = "{prefix}drawing.png"\ncomposite_normal = "{prefix}normal.png"\n'
    for k,v in anchors.items():
        a,b=to_pixels(v)
        text+=f'metadata/{k}_uv = {vec(a/W,b/H)}\n'
    text+='layers = Array[ExtResource("2")](['+', '.join(f'SubResource("{k}")' for k in masks)+'])\n'
    (out/(key+".rig.tres")).write_text(text,encoding="utf-8")
    return {"source": src.name, "author_drawing": spec[0] is not None,
            "sha256":hashlib.sha256(src.read_bytes()).hexdigest(), "canvas":[W,H], "height_m":height, "pins":anchors}

def main():
    arg=argparse.ArgumentParser(description=__doc__)
    arg.add_argument("--ingest", action="store_true", help="Copy supplied files, without editing them.")
    arg.add_argument("--pose", action="append", default=[], help="KEY=/path/to/edited/pose.png")
    arg.add_argument("--only", action="append", default=[], help="Regenerate only named key")
    args=arg.parse_args()
    provided={k:Path(p).expanduser() for k,p in (base.split("=",1) for base in args.pose)}
    for k in provided:
        if k not in SPECS:arg.error("Unknown pose "+k)
    SOURCES.mkdir(exist_ok=True,parents=True)
    (SOURCES/".gdignore").touch()
    if args.ingest:
        # The upright and cross-legged adaptations share the same untouched
        # reference; do not write their pose pixels over the original PNG.
        source_boy=Path.home()/"Downloads"/"1797904151814.png"
        shutil.copyfile(source_boy,SOURCES/source_boy.name)
    record=DEST/"provenance.json"
    records=json.loads(record.read_text()) if record.exists() else {}
    for key,spec in SPECS.items():
        if args.only and key not in args.only:continue
        author=spec[0]
        src=SOURCES/((author or key)+".png")
        if args.ingest and author:
            shutil.copyfile(Path.home()/"Downloads"/src.name,src)
        if key in provided:shutil.copyfile(provided[key],src)
        if not src.exists():
            print("UNAVAILABLE",key)
            continue
        records[key]=build(src,key,spec)
        if key in ("swing_boy","boy_ground"):records[key]["pose_reference"]="1797904151814.png"
        if key=="holiday_hold":records[key]["pose_reference"]=["father_carry.png","1797904613781.png"]
        if key=="girl_vision_down":records[key]["pose_reference"]=["girl_glass_reach.png","1797903144625.png"]
        print("BUILT",key,records[key]["canvas"],flush=True)
    record.write_text(json.dumps(records,ensure_ascii=False,indent=2)+"\n")
if __name__=="__main__":main()

