#!/usr/bin/env python3
"""Build the active Angel art from the user's 21 registered RGBA cutouts.

Inputs are read-only. Composition happens at 2x; final lossless cels match rig coordinates.
Incomplete pose sets inherit only unprovided art from the archived pose.
Do not rerun rebuild_angel_standing_rigs.py to update this live art.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import subprocess
import sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from pack_character_rig import build_sdf_field, write_import_preset

ROOT = Path(__file__).resolve().parents[1]
A = ROOT / 'assets/characters/angel/rig'
OUT = A / 'supplied_v3'
SEATED = ROOT / 'assets/textures/characters/angelessa'
SEATED_RIG = ROOT / 'scenes/characters/angelessa'
SIZE = (672, 1492)
FULL = (1344, 2984)
PARAMS = {
    'provided': ('053984e11bfaf8f3', ('wing_l','wing_r','legs','torso','arm_left','arm_right','head','hair','hair_back','mouth')),
    'crossed': ('3daf0dc7988c339c', ('wing_l','arm_right','arm_left','hair','hair_back')),
    'thinking': ('1e606d409ea2bfb9', ('arm_left','head','mouth')),
    'hair_touch': ('5be23287445168d6', ('arm_left','head','mouth')),
}
ORDER = ('wing_l','wing_r','hair_back','legs','arm_right','torso','head','hair','arm_left','mouth')
SEATED_ORDER = {
    'opening': ('wing_l','wing_r','torso','legs','foot','lap','arm_right','arm_left','hair_back','head'),
    'cheek': ('wing_l','wing_r','legs','foot','torso','lap','arm_right','arm_left','hair_back','head','neckline'),
}


def res(p):
    return 'res://' + p.relative_to(ROOT).as_posix()


def clean(p, size):
    im = Image.open(p).convert('RGBA')
    if im.size != size:
        im = im.resize(size,Image.Resampling.LANCZOS)
    a = np.array(im)
    a[a[...,3] < 16] = 0  # Residual extraction haze has no visible coverage.
    return Image.fromarray(a)


def inside(img, mask):
    result = img.copy()
    result.putalpha(ImageChops.multiply(result.getchannel('A'), mask))
    return result


def polygon(pts, blur=1):
    m = Image.new("L",FULL)
    ImageDraw.Draw(m).polygon([(round(x*2),round(y*2)) for x,y in pts], fill=255)
    return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m


def layer_stack(order, parts):
    im = Image.new('RGBA', next(iter(parts.values())).size)
    owner = np.zeros((im.height, im.width),np.uint8)
    for i,k in enumerate(order,1):
        layer = parts[k]
        im.alpha_composite(layer)
        owner[np.asarray(layer.getchannel('A'))>114] = i
    return im,owner


def erase_lip_base(im, lip, center, canvas_scale=2):
    # Reuse neighbouring face pigment under the mouth; avoid a second
    # drawn lip when the mouth bone opens/closes. Never flatten the face map.
    cx,cy = center
    a = np.array(im)
    wing = np.asarray(lip.getchannel('A').filter(ImageFilter.MaxFilter(5))) > 25
    local = np.zeros(wing.shape,bool)
    f = canvas_scale
    local[(cy-15)*f:(cy+16)*f,(cx-18)*f:(cx+19)*f] = True
    copy = np.roll(a, -10*f, axis=0)
    active=wing & local & (a[...,3]>110) & (copy[...,3]>110) & (a[...,0] < 174)
    a[active,:3] = copy[active,:3]
    return Image.fromarray(a)


def rgb_smooth(im, radius):
    return np.asarray(Image.fromarray(np.uint8(np.clip(im,0,1)*255)).filter(
        ImageFilter.GaussianBlur(radius)), dtype=np.float32)/255


def surface(out, comp, owner, order):
    """Neutral hue gates and a gentle per-material shape, not embossed ink."""
    p=np.asarray(comp,dtype=np.float32)/255.
    ink=.27*p[...,0]+.63*p[...,1]+.10*p[...,2]
    red,green,blue,a=p.transpose((2,0,1))
    clamp=lambda x:np.clip(x,0.,1.)
    gate=lambda x:clamp(x)**2*(3.-2.*clamp(x))
    body = ~np.isin(owner,[order.index(k)+1 for k in ('wing_l','wing_r')])
    wing = a*(~body)
    skin = a*body*gate((red-green-.06)*15)*gate((red-.47)*7)
    cloth = a*body*gate((blue-red+.015)*16)*gate((blue-.24)*7)*(1.-skin)
    hairzone = np.isin(owner,[order.index(k)+1 for k in ('hair','hair_back','head') if k in order])
    hair = a*hairzone*gate((green-blue-.045)*13)*gate((green-.44)*6)*(1.-skin)
    r = 2 if comp.height>2000 else 1
    masks=np.stack((rgb_smooth(skin,2*r),rgb_smooth(wing,3*r)*.75,
                    rgb_smooth(cloth,2*r),rgb_smooth(hair,2*r)),axis=2)
    mask_path=out/'materials.png'
    Image.fromarray(np.uint8(clamp(masks)*255)).save(mask_path,optimize=True)
    write_import_preset(mask_path,0,0,False,True)

    grad=np.zeros((*a.shape,2),np.float32)
    for zone,sm,wide,gain in ((wing,3,13,6.0),(cloth,4,19,7.0),(hair,3,14,4.0)):
        small=rgb_smooth(zone*ink,sm*r)/np.maximum(.05,rgb_smooth(zone,sm*r))
        broad=rgb_smooth(zone*ink,wide*r)/np.maximum(.05,rgb_smooth(zone,wide*r))
        dy,dx=np.gradient((small*.37+broad*.63)*gain*r)
        grad+=np.stack((-dx,-dy),2)*rgb_smooth(zone,3*r)[...,None]
    grad*=((1.-skin)*gate((rgb_smooth(a,5*r)-.83)*8.))[...,None]
    extent=np.linalg.norm(grad,axis=2)
    grad*=np.minimum(1.,.24/np.maximum(extent,.001))[...,None]
    xyz=np.dstack((grad,np.ones(a.shape,np.float32)))
    xyz/=np.linalg.norm(xyz,axis=2)[...,None]
    normal_path=out/'relief.png'
    Image.fromarray(np.uint8(np.rint((xyz*.5+.5)*255))).save(normal_path,optimize=True)
    write_import_preset(normal_path,0,1,False,True)


def register_defs(src,out,order,parts):
    src_text=src.read_text()
    # Resource UIDs of archived definitions must not resolve to the new art.
    src_text=re.sub(r' uid="uid://[^"]+"(?=\])','',src_text,count=1)
    def patch(m):
        block=m.group(0)
        key=re.search(r'^key = "(.*?)"',block,re.M)
        if not key:
            return block
        k=key[1]
        z=order.index(k)
        block=re.sub(r'^(packed_texture_path|packed_normal_path|content_offset|content_size|normal_path|z_index) = .*\n','',block,flags=re.M)
        block=re.sub(r'^texture_path = ".*?"$',f'texture_path = "{res(out/(k+".png"))}"\nz_index = {z}',block,flags=re.M)
        # Wing pivots are at the shoulder side of each supplied feather, not
        # at the middle of the old plate. Arms retain the story hand contacts.
        if src.name == 'angel_provided.rig.tres':
            piv={'wing_l':(280,340),'wing_r':(407,345),'head':(334,280),'arm_left':(241,329),'arm_right':(429,321),'torso':(318,563),'hair_back':(350,160),'mouth':(297,245)}
            if k in piv:
                x,y=piv[k]
                block=re.sub(r'^pivot = Vector2\(.*?\)$',f'pivot = Vector2({x}, {y})',block,flags=re.M)
        return block
    src_text=re.sub(r'\[sub_resource type="Resource"[^\]]*\].*?(?=\n\[|\Z)',patch,src_text,flags=re.S)
    src_text=re.sub(r'^composite_normal = ".*?"$',f'composite_normal = "{res(out/"relief.png")}"',src_text,flags=re.M)
    ref=f'reference_texture = "{res(out/"neutral.png")}"'
    if 'reference_texture' in src_text: src_text=re.sub(r'^reference_texture = ".*?"$',ref,src_text,flags=re.M)
    else: src_text=src_text.rstrip()+'\n'+ref+'\n'
    path=out/src.name
    path.write_text(src_text)
    for k,data in parts.items():
        target = SIZE if data.size == FULL else data.size
        data.resize(target,Image.Resampling.LANCZOS).save(out/(k+'.png'),optimize=True)
    return path


def raw_art(downloads, only=None, registered=None):
    rigs=[]
    provpath=OUT/'supplied_provenance.json'
    provenance=json.loads(provpath.read_text()) if only and provpath.exists() else {}
    for pose,(prefix,keys) in PARAMS.items():
        if only and pose != only:
            continue
        old=A/'sliced_v2'/pose
        out=OUT/pose
        if registered is None:
            out.mkdir(parents=True,exist_ok=True)
        sources={k:downloads/f'Gemini_Generated_Image_{prefix}{f" {i}" if i>1 else ""}.png' for i,k in enumerate(keys,1)}
        supplied={k:clean(p,FULL) for k,p in sources.items()}
        old_parts={k:clean(old/f'{k}.png',FULL) for k in ORDER}
        order = ORDER
        parts = old_parts | supplied
        if pose == 'provided':
            # Cover the open sleeve joins with the supplied shoulder caps.
            # Both shoulders and the collar are actual provided pigment.
            order = ('wing_l','wing_r','hair_back','legs','arm_left','arm_right','head','torso','hair','mouth')
            parts['hair_back']=inside(parts['hair_back'],polygon([(70,124),(253,98),(357,108),(608,105),(607,820),(69,820)]))
            parts['head']=erase_lip_base(parts['head'],parts['mouth'],(297,246))
        elif pose == 'crossed':
            order = ('wing_l','wing_r','hair_back','legs','torso','arm_right','head','hair','arm_left','mouth')
            # The near sleeve slice accidentally repeats the other hand.
            # Keep the actual near elbow and its own hand, not a second set
            # of fingertips. The cuff detail is not in this extracted PNG.
            parts['arm_left']=inside(parts['arm_left'],polygon([(155,311),(395,306),(398,442),(395,574),(154,570),(152,491),(176,452),(218,423),(207,402),(150,399)]))
            orig=np.array(old_parts['torso'])
            xx,yy=np.meshgrid(np.arange(FULL[0])/2,np.arange(FULL[1])/2)
            gold=(orig[...,0]>127)&(orig[...,1]>90)&(orig[...,2]<np.minimum(orig[...,0],orig[...,1])*.82)
            patch=gold&(xx>310)&(xx<352)&(yy>449)&(yy<501)
            im=np.array(parts['arm_left'])
            im[patch]=orig[patch]
            parts['arm_left']=Image.fromarray(im)
            # Back donor remains visible down the locks but does not print a
            # second hairline or hide the enclosed ear.
            hair_gate=polygon([(148,198),(331,198),(393,219),(464,218),(586,205),(594,812),(141,817)])
            parts['hair_back']=inside(parts['hair_back'],hair_gate)
        else:
            dx = 0 if pose == 'thinking' else 17
            # The supplied heads include stray side pigment and extra nude
            # neck fill beyond the dress' standing collar. Keep the new
            # face, strip only that unregistered area. The known collar
            # and fringe continue to cover the real cut.
            gate=polygon([(225+dx,108),(423+dx,99),(434+dx,258),
                          (415+dx,276),(390+dx,301),(370+dx,326),
                          (331+dx,336),(310+dx,316),(274+dx,306),(237+dx,277)])
            under=old_parts['head'].copy()
            under.alpha_composite(inside(parts['head'],gate))
            parts['head']=erase_lip_base(under,parts['mouth'],(306+dx,275))
        comp,owner=layer_stack(order,parts)
        if registered is not None:
            registered(pose, order, parts, comp, owner)
            continue
        comp.resize(SIZE,Image.Resampling.LANCZOS).save(out/'neutral.png',optimize=True)
        write_import_preset(out/'neutral.png',0,0,True,True)
        surface(out,comp.resize(SIZE,Image.Resampling.LANCZOS),
                np.array(Image.fromarray(owner).resize(SIZE,Image.Resampling.NEAREST)),order)
        rigs.append(register_defs(old/f'angel_{pose}.rig.tres',out,order,parts))

        before=np.asarray(Image.open(A/pose/'drawing.png').convert('RGBA'))
        after=np.asarray(comp.resize(SIZE,Image.Resampling.LANCZOS))
        vis=(before[...,3]>32)|(after[...,3]>32)
        d=np.abs(before.astype(np.int16)-after.astype(np.int16)).max(2)
        supplied_winners={k:int((owner==order.index(k)+1).sum()) for k in supplied}
        provenance[pose]={'source_files':{k:{'file':p.name,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for k,p in sources.items()},
            'archived_fallback_keys':list(k for k in ORDER if k not in keys),
            'primary_color_pixels_at_2x':supplied_winners,
            'direct_raw_RGB_pixels_at_2x':{k:int(((owner==order.index(k)+1) & (np.max(np.abs(np.asarray(parts[k],dtype=np.int16)[...,:3] - np.asarray(supplied[k],dtype=np.int16)[...,:3]),axis=2)<=1) & (np.asarray(supplied[k])[...,3]>114)).sum()) for k in supplied},
            'visible_RGBA_delta_over_8_at_1x':int(((d>8)&vis).sum()),
            'total_visible_at_1x':int(vis.sum())}
        assert all(v>3 for v in supplied_winners.values()), (pose,supplied_winners)
    if registered is not None:
        return rigs
    (OUT/'supplied_provenance.json').write_text(json.dumps(provenance,indent=2)+'\n')
    print(json.dumps({k:[v['visible_RGBA_delta_over_8_at_1x'],v['total_visible_at_1x'],v['primary_color_pixels_at_2x']] for k,v in provenance.items()},indent=2))
    return rigs


SEATED_INPUTS = {
    # Full original preserves the exact rest painting; split sources reserve
    # actual hidden donor pigment for the joints where it was supplied.
    'opening':('1797643797743.png',{
        'legs':'1797643903638.png','foot':'1797643903638.png',
        'head':'1797643905340.png','hair_back':'1797643906509.png',
        'wing_l':'1797643907758.png','wing_r':'1797643907758.png',
        'arm_left':'1797643908610.png','arm_right':'1797643908610.png',
        'torso':'1797643909411.png','lap':'1797643909411.png',
    }),
    'cheek':('1797641244310.png',{
        'legs':'1797641846687.png','foot':'1797641846687.png',
        'head':'1797641798993.png','hair_back':'1797641810966.png',
        'wing_l':'1797641807595.png','wing_r':'1797641807595.png',
        'arm_left':'1797641798477.png','arm_right':'1797641798477.png',
        'torso':'1797641847654.png','lap':'1797641847654.png','neckline':'1797641847654.png',
    }),
}


def seated_art(downloads, preview=None):
    rigs=[]
    provenance={}
    for pose,order in SEATED_ORDER.items():
        old=SEATED/'sliced'/pose
        out=preview/pose if preview else SEATED/'authored_v3'/pose
        out.mkdir(parents=True,exist_ok=True)
        filename = 'angelessa_pose2.rig.tres' if pose == 'opening' else 'angelessa.rig.tres'
        topology={k:clean(old/f'{k}.png',(592,1032)) for k in order}
        template,owner=layer_stack(order,topology)
        source_file,cutouts=SEATED_INPUTS[pose]
        original=Image.open(downloads/source_file).convert('RGBA')
        assert original.size==(1856,2122), (source_file,original.size)
        solid_bbox=lambda im:im.getchannel('A').point(lambda a:255 if a>90 else 0).getbbox()
        src_box=solid_bbox(original); dst_box=solid_bbox(template)
        sx=(dst_box[2]-dst_box[0])/(src_box[2]-src_box[0])
        sy=(dst_box[3]-dst_box[1])/(src_box[3]-src_box[1])
        offsets=(dst_box[0]-src_box[0]*sx,dst_box[1]-src_box[1]*sy)
        mapping=(1/sx,0,-offsets[0]/sx,0,1/sy,-offsets[1]/sy)
        def align(im):
            return im.transform(template.size,Image.Transform.AFFINE,mapping,Image.Resampling.BICUBIC)
        resting=np.array(align(original))
        resting[resting[...,3]<16]=0
        old_pixels=np.asarray(template)
        new_opaque=resting[...,3]>120; old_opaque=old_pixels[...,3]>120
        iou=float((new_opaque&old_opaque).sum()/(new_opaque|old_opaque).sum())
        assert iou>.993, (pose,iou)
        assert np.all(np.abs(np.array(solid_bbox(Image.fromarray(resting)))-np.array(dst_box))<=1)
        # The old authored cuts only describe who moves; not one old visible
        # RGB pixel is substituted for the registered original rest drawing.
        for cut_id,k in enumerate(order,1):
            alpha=np.asarray(topology[k].getchannel('A'))
            owner[(owner==0)&(alpha>7)]=cut_id
        for radius in (3,7,13):
            for cut_id,k in enumerate(order,1):
                band=np.asarray(topology[k].getchannel('A').filter(ImageFilter.MaxFilter(radius)))>110
                owner[(owner==0)&band&(resting[...,3]>0)]=cut_id
        owner[(owner==0)&(resting[...,3]>0)]=order.index('torso')+1
        images={stem:np.asarray(align(Image.open(downloads/stem).convert('RGBA'))) for stem in set(cutouts.values())}
        parts={}
        hidden_rgb_counts={}
        for cut_id,k in enumerate(order,1):
            patch=np.zeros(resting.shape,np.uint8)
            is_front=owner==cut_id
            patch[is_front]=resting[is_front]
            base=np.asarray(topology[k])
            donor=images[cutouts[k]]
            # Hidden intersections may take real cutout paint, provided the
            # established underlap already covers it and the visible original
            # is opaque. This never prints a second face/sleeve/gap at rest.
            under=(owner>cut_id)&(base[...,3]>48)&(resting[...,3]==255)&(donor[...,3]>64)
            modest=np.max(np.abs(base[...,:3].astype(np.int16)-donor[...,:3].astype(np.int16)),axis=2)<64
            under&=modest
            patch[under]=donor[under]
            hidden_rgb_counts[k]=int(under.sum())
            parts[k]=Image.fromarray(patch)
        comp,owner=layer_stack(order,parts)
        merged=np.asarray(comp)
        assert np.array_equal(resting[resting[...,3]>0],merged[resting[...,3]>0]), pose
        comp.save(out/'neutral.png',optimize=True)
        if not preview:
            write_import_preset(out/'neutral.png',0,0,True,True)
            surface(out,comp,owner,order)
            rigs.append(register_defs(SEATED_RIG/filename,out,order,parts))
        changed=np.max(np.abs(old_pixels.astype(np.int16)-resting.astype(np.int16)),axis=2)>8
        visible=(old_pixels[...,3]>32)|(resting[...,3]>32)
        provenance[pose] = {'visible_source':source_file,'visible_source_size':list(original.size),
            'files_sha256':{f:hashlib.sha256((downloads/f).read_bytes()).hexdigest() for f in [source_file]+sorted(set(cutouts.values()))},
            'hidden_cutout_pixels':hidden_rgb_counts,'staging_silhouette_iou':iou,
            'aligned_visible_RGBA_delta_over_8':int((changed&visible).sum()),
            'original_to_canvas':[sx,sy,*offsets],'feet_pivot':[380,1016],
            'neutral_RGBA_parity_to_registered_source':True}
    (preview if preview else SEATED/'authored_v3').joinpath('source_provenance.json').write_text(json.dumps(provenance,indent=2)+'\n')
    print(json.dumps(provenance,indent=2))
    return rigs


def pack(rigs,out,fields,standing):
    args=[sys.executable,str(ROOT/'tools/pack_character_rig.py'),'--out',str(out),'--fields-out',fields]
    for rig in rigs: args+=['--rig',str(rig)]
    subprocess.run(args,cwd=ROOT,check=True)
    mpath=out/'manifest.json'
    manifest=json.loads(mpath.read_text())
    for info in manifest['layers'].values():
        dest=ROOT/info['packed'][6:]
        write_import_preset(dest,0,0,True,True)
    # Continuous technical hull across sewn garments and the locked lap.
    for pose in rigs:
        keys=['legs','torso'] if standing else ['legs','torso','lap']
        paths=[pose.parent/f'{k}.png' for k in keys]
        alpha=np.maximum.reduce([np.asarray(Image.open(p).convert('RGBA').getchannel('A')) for p in paths])
        y,x = np.nonzero(alpha>16)
        x0,y0=max(0,int(x.min())-4),max(0,int(y.min())-4)
        x1,y1=min(alpha.shape[1],int(x.max())+5),min(alpha.shape[0],int(y.max())+5)
        f=out/'fields'/f'{pose.parent.name}_sewn_f.png'
        build_sdf_field(alpha[y0:y1,x0:x1],f)
        write_import_preset(f,0,0,False,False)
        s=1
        spec={'field_path':res(f),'bounds':[x0/s,y0/s,(x1-x0)/s,(y1-y0)/s]}
        for p in paths: manifest['fields'][res(p)]=spec
    mpath.write_text(json.dumps(manifest,indent=2)+'\n')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--sources',type=Path,default=Path.home()/'Downloads')
    modes=parser.add_mutually_exclusive_group()
    modes.add_argument('--only-standing-pose',choices=PARAMS)
    modes.add_argument('--only-seated',action='store_true')
    modes.add_argument('--seated-preview',type=Path)
    options=parser.parse_args()
    if options.seated_preview:
        seated_art(options.sources,options.seated_preview)
    else:
        if not options.only_seated:
            standing_path=OUT/'packed'/'manifest.json'
            previous=(json.loads(standing_path.read_text()) if options.only_standing_pose else None)
            pack(raw_art(options.sources,options.only_standing_pose),OUT/'packed','res://scenes/characters/angel/angel_supplied_fields.res',True)
            if previous:
                partial=json.loads(standing_path.read_text())
                previous['fields'].update(partial['fields'])
                previous['layers'].update(partial['layers'])
                standing_path.write_text(json.dumps(previous,indent=2)+'\n')
        if not options.only_standing_pose:
            pack(seated_art(options.sources),SEATED/'authored_v3'/'packed','res://scenes/characters/angelessa/angelessa_authored_fields.res',False)
