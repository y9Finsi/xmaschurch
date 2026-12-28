#!/usr/bin/env python3
"""Build four registered standing Angel cels, keeping the visible author RGBA.

The 1344x2984 user layers are 2x masks for the three 672x1492 alternate
poses. Collapsing their visible source colors onto the cel would repaint it.
Use compatible mask pixels to assign the approved drawing instead. Near hidden
joints, underlap is synthesized solely from adjacent same-part pigment.
"""
from pathlib import Path
import hashlib
import json
import re
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from rebuild_angel_seated_rigs import underlap

ROOT = Path(__file__).resolve().parents[1]
A = ROOT/'assets/characters/angel/rig'
D = Path.home()/'Downloads'
SIZE = (672,1492)
POSES = {
    'provided':('053984e11bfaf8f3',10,(328,1480),'angel_provided_idle','стойка'),
    'crossed':('3daf0dc7988c339c',5,(294.5,1428),'angel_crossed','руки скрещены'),
    'thinking':('1e606d409ea2bfb9',3,(302.7,1472),'angel_thinking','задумалась'),
    'hair_touch':('5be23287445168d6',3,(323.5,1475),'angel_hair_touch','касается волос'),
}
ORDER = ('wing_l','wing_r','hair_back','legs','torso','arm_left','arm_right','head','hair','mouth')
PARENT = ('torso','torso','head','','legs','torso','torso','torso','head','head')


def poly(points):
    im=Image.new('1',SIZE)
    ImageDraw.Draw(im).polygon(points, fill=1)
    return np.asarray(im,dtype=bool)


def src_image(path):
    im=Image.open(path).convert('RGBA')
    assert im.size==SIZE, (path,im.size)
    return im


def rgb_match(raw, source):
    d=np.abs(np.asarray(raw)[...,:3].astype(np.int16)-source[...,:3]).max(2)
    a=np.asarray(raw)[...,3]
    seed=(d<35)&(a>32)&(source[...,3]>0)
    # Close tiny gaps where the numbered input's antialias differs, not entire
    # regions behind other objects. Keep the approved silhouette unmodified.
    clean=np.asarray(Image.fromarray((seed*255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5)))>0
    return (seed|clean)&(a>28)


def write_def(path, pose, pivots, parts, basis):
    _,_,feet,rig_id,title=POSES[pose]
    lines=['[gd_resource type="Resource" script_class="SpriteRigDef" format=3]',
        '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]',
        '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]']
    for z, k in enumerate(ORDER):
        dest=path.parent/f'{k}.png'
        part=parts[k]
        area=np.count_nonzero(np.asarray(part)[...,3]>32)
        assert area > (5 if k == 'mouth' else 25), (pose,k,area)
        part.save(dest,optimize=True)
        px,py=pivots[z]
        lines.append('\n'.join((f'[sub_resource type="Resource" id="{k}"]',
            'script = ExtResource("2")',f'key = "{k}"',f'parent = "{PARENT[z]}"',
            f'pivot = Vector2({px}, {py})',f'z_index = {z}',
            f'texture_path = "res://{dest.relative_to(ROOT).as_posix()}"',
            f'normal_path = "res://{(basis/"normal.png").relative_to(ROOT).as_posix()}"')))
    subs=', '.join(f'SubResource("{r}")' for r in ORDER)
    lines.append('\n'.join(('[resource]','script = ExtResource("1")',f'id = "{rig_id}"',
        f'display_name = "Ангел · {title}"','canvas_size = Vector2i(672, 1492)',
        f'feet_pivot = Vector2({feet[0]}, {feet[1]})',f'ground_pivot = Vector2({feet[0]}, {feet[1]})',
        f'layers = Array[ExtResource("2")]([{subs}])',
        f'composite_normal = "res://{(basis/"normal.png").relative_to(ROOT).as_posix()}"',
        f'reference_texture = "res://{(basis/"drawing.png").relative_to(ROOT).as_posix()}"','')))
    path.write_text('\n\n'.join(lines))


def build():
    report={}
    for pose,(prefix,count,feet,*_) in POSES.items():
        basis=A/pose
        out=A/'sliced_v2'/pose
        out.mkdir(parents=True,exist_ok=True)
        raw_paths=[D/(f'Gemini_Generated_Image_{prefix}'+(f' {i}' if i>1 else '')+'.png') for i in range(1,count+1)]
        source_paths=raw_paths+[basis/'drawing.png',basis/'normal.png']
        art=src_image(basis/'drawing.png')
        source=np.asarray(art)
        # Keep canonical, authored rest colors and precisely measure them below.
        inputs=[Image.open(p).convert('RGBA').resize(SIZE,Image.Resampling.BOX) for p in raw_paths]
        masks=[rgb_match(im,source) for im in inputs]
        alpha=lambda name: np.asarray(src_image(basis/f'{name}.png'))[...,3]>32
        owners=np.full(source.shape[:2],ORDER.index('torso'),dtype=np.uint8)
        def assign(key,mask): owners[mask]=ORDER.index(key)
        yy,xx=np.ogrid[:1492,:672]
        if pose=='provided':
            # These nine crops are the already-registered variants of input
            # 1–9 (some were translated/scaled to align the shoulders). Pull
            # their ownership from those approved atlases, not unshifted alpha.
            for k in ('wing_l','wing_r','hair_back','legs','arm_left','torso','arm_right','head','hair'):
                assign(k,alpha(k))
            lip=(np.asarray(Image.fromarray((masks[9]*255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7)))>0)&poly([(274,230),(316,230),(317,262),(276,263)])
            assign('mouth',lip)
            pivots=[(224,352),(452,352),(353,287),feet,(332,571),(250,326),(441,333),(332,296),(333,151),(298,251)]
        else:
            dx=0 if pose=='crossed' else (7 if pose=='thinking' else 23)
            wl=poly([(0,198),(192+dx,200),(213+dx,298),(181+dx,390),(150+dx,552),(154+dx,662),(160+dx,743),(0,754)])
            wr=poly([(455+dx,202),(671,206),(671,926),(438+dx,936),(408+dx,1012),(413+dx,748),(449+dx,650),(461+dx,485),(448+dx,326)])
            # Left and right feather profiles are original where they remain
            # visible. Their material, dark ink, and silhouette are untouched.
            assign('wing_l',wl|alpha('wing_l'))
            assign('wing_r',wr|alpha('wing_r'))
            waist=np.interp(np.arange(672), [0,143+dx,199+dx,260+dx,292+dx,321+dx,376+dx,414+dx,672],
                            [626,619,582,552,592,582,556,624,740])
            skirt=poly([(0,620),(153+dx,572),(260+dx,547),(375+dx,533),(419+dx,602),(425+dx,690),(421+dx,794),(421+dx,883),(429+dx,962),(671,1220),(671,1491),(0,1491)])
            assign('legs',((yy>=waist)&skirt)|((yy>1020)&(source[...,3]>0)))
            if pose=='crossed':
                # 1 = left wing; 2/3 are the interlocked sleeve/hand pair;
                # 4 = hair front; 5 = full under-hair with inpainted areas.
                assign('wing_l',masks[0] & wl)
                face=poly([(224,161),(288,135),(363,157),(406,204),(409,249),(385,292),(350,311),(319,309),(278,290),(248,267),(224,236)])
                ab=poly([(212,120),(440,90),(455,226),(450,332),(454,424),(503,462),(561,533),(553,682),(411,774),(404,650),(369,599),(279,558),(238,545),(164,445),(167,275)])
                assign('hair_back',masks[4]&ab&~face)
                assign('head',face)
                assign('arm_left',masks[2]&poly([(159,317),(354,309),(399,446),(398,554),(171,552),(144,444)]))
                assign('arm_right',masks[1]&poly([(157,313),(463,313),(471,559),(161,556)]))
                assign('hair',masks[3])
                assign('mouth',poly([(285,258),(315,258),(318,272),(286,274)])&face)
            else:
                arm_r=poly([(409+dx,326),(456+dx,316),(473+dx,363),(466+dx,522),(477+dx,606),(485+dx,676),(490+dx,714),(485+dx,785),(467+dx,836),(424+dx,858),(403+dx,790),(410+dx,710),(398+dx,618),(393+dx,535),(400+dx,429)])
                face=poly([(236+dx,154),(280+dx,133),(349+dx,146),(401+dx,182),(419+dx,231),(408+dx,275),(386+dx,309),(352+dx,336),(310+dx,321),(275+dx,304),(239+dx,279),(232+dx,234)])
                # The supplied head is under the fringe. Only matching source
                # pigment within the actual head anatomy assigns this bone.
                assign('head',face|masks[1]&poly([(221+dx,154),(390+dx,115),(434+dx,172),(435+dx,281),(377+dx,344),(227+dx,349)]))
                hair_front=poly([(184+dx,94),(233+dx,54),(333+dx,46),(444+dx,82),(464+dx,184),(462+dx,287),(424+dx,326),(409+dx,393),(361+dx,455),(353+dx,410),(368+dx,344),(373+dx,294),(388+dx,280),(402+dx,250),(396+dx,217),(369+dx,199),(348+dx,174),(319+dx,167),(289+dx,156),(268+dx,167),(245+dx,176),(236+dx,242),(260+dx,274),(245+dx,300),(230+dx,365),(209+dx,407),(176+dx,452),(143+dx,462),(159+dx,408),(162+dx,375),(206+dx,320),(205+dx,291),(193+dx,268),(177+dx,206)])
                back=poly([(392+dx,293),(448+dx,289),(466+dx,357),(469+dx,445),(505+dx,478),(553+dx,527),(581+dx,572),(566+dx,684),(506+dx,753),(468+dx,774),(449+dx,753),(428+dx,710),(423+dx,638),(406+dx,575)])
                assign('hair_back',back)
                assign('hair',hair_front)
                assign('arm_right',arm_r & ~hair_front)
                assign('arm_left',masks[0])
                assign('mouth',masks[2]&poly([(275+dx,256),(335+dx,256),(338+dx,296),(281+dx,296)]))
            pivots=[(215+dx,390),(455+dx,390),(407+dx,283),feet,(330+dx,567),
                    (221+dx,338),(430+dx,343),(328+dx,313),(317+dx,141),(305+dx,274)]
        # No isolated wing inks or pixels of long dress travel with the
        # breathing torso merely because they fell between two input masks.
        is_torso=lambda: owners==ORDER.index('torso')
        assign('hair',is_torso()&(yy<195))
        assign('head',is_torso()&(yy<297)&(xx>224)&(xx<421))
        assign('wing_l',is_torso()&(xx<144)&(yy<1020))
        assign('wing_r',is_torso()&(xx>503)&(yy<1020))
        assign('legs',is_torso()&(yy>640))
        parts={k:underlap(source, owners==i, owners>i,9 if k in ('legs','torso','head','hair_back') else 5) for i,k in enumerate(ORDER)}
        before=np.asarray(art)
        comp=Image.new('RGBA',SIZE)
        for k in ORDER: comp.alpha_composite(parts[k])
        after=np.asarray(comp)
        visible=(before[...,3]>0)
        changed=int(np.count_nonzero(np.any(before[visible]!=after[visible],axis=1)))
        assert changed==0 and np.array_equal(before[...,3],after[...,3]),(pose,changed)
        dest=out/(f'angel_{pose}.rig.tres')
        write_def(dest,pose,pivots,parts,basis)
        report[pose]={'raw_layers':count,'layer_keys':list(ORDER),'matching_raw_mask_pixels':[int(a.sum()) for a in masks],
            'source_files_sha256':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in source_paths},
            'visible_pixels':int(visible.sum()),'neutral_RGBA_differences':changed,
            'source_feet_anchor':list(feet)}
    # Include the old authored standing cel as fallback/reference without
    # overwriting or activating it: only the four named story cels are live.
    old=A/'idle/angel_idle.rig.tres'
    fallback=A/'sliced_v2/legacy'; fallback.mkdir(exist_ok=True)
    text=re.sub(r' uid="uid://[^"]+"(?=\])','',old.read_text(),count=1)
    (fallback/'angel_idle_legacy.rig.tres').write_text(text)
    (A/'sliced_v2/standing_parity.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({k:{'layers':v['layer_keys'],'visible':v['visible_pixels'],'diff':v['neutral_RGBA_differences'],'raw_mask_px':v['matching_raw_mask_pixels']} for k,v in report.items()},indent=2))


def weld_fields():
    # One continuous hull across the skirt/corset joint, rather than a separate
    # SDF bevel on two overlapping pieces of the same cloth.
    from pack_character_rig import build_sdf_field, write_import_preset
    dst=ROOT/'assets/characters/angel_rebuilt_opt'
    path=dst/'manifest.json'
    m=json.loads(path.read_text())
    for pose in POSES:
        stem=A/'sliced_v2'/pose
        paths=[stem/f'{k}.png' for k in ('legs','torso')]
        alpha=np.maximum(*[np.asarray(src_image(p))[...,3] for p in paths])
        y,x = np.nonzero(alpha>16)
        x0,y0=max(0,int(x.min())-4),max(0,int(y.min())-4)
        x1,y1=min(SIZE[0],int(x.max())+5),min(SIZE[1],int(y.max())+5)
        f=dst/'fields'/f'{pose}_sewn_dress_f.png'
        build_sdf_field(alpha[y0:y1,x0:x1],f)
        write_import_preset(f,0,0,False,False)
        info={'field_path':'res://'+f.relative_to(ROOT).as_posix(),'bounds':[x0,y0,x1-x0,y1-y0]}
        for p in paths: m['fields']['res://'+p.relative_to(ROOT).as_posix()]=info
    path.write_text(json.dumps(m,indent=2)+'\n')


if __name__=='__main__':
    import sys
    weld_fields() if sys.argv[1:]==['--weld-packed-fields'] else build()
