#!/usr/bin/env python3
"""Build registered Cook and Watchman cutout layers from the owner's ten PNGs.

Usage (numpy, pillow, opencv-python-headless):
  python3 assemble.py --downloads ~/Downloads --project <Godot root> --proof <dir>
No author input is rewritten. All visible rest pixels are restored from the
existing in-game reference. The supplied coat/cloth underneath cover only
occluded joints. Reusing these exact sources avoids another generated artwork.
"""
from pathlib import Path
import argparse, collections, hashlib, json
import cv2 as cv
import numpy as np
from PIL import Image, ImageDraw

def read(p): return np.array(Image.open(p).convert("RGBA"))
def png(p,a): p.parent.mkdir(parents=True,exist_ok=True); Image.fromarray(a).save(p,optimize=True)
def source_hash(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def affine(src, rows, wh): return cv.warpAffine(src,np.float32(rows),wh,flags=cv.INTER_CUBIC)
def primary_mask(a, size=200):
    mask=np.uint8(a>93)
    n,ids,stats,_=cv.connectedComponentsWithStats(mask,connectivity=8)
    valid=stats[:,cv.CC_STAT_AREA]>=size
    valid[0]=False
    return valid[ids]
def dilation(mask, radius):
    return cv.dilate(np.uint8(mask),cv.getStructuringElement(cv.MORPH_ELLIPSE,(radius*2+1,radius*2+1)))>0
def nearest(mask):
    dist,ids=cv.distanceTransformWithLabels(np.uint8(~mask),cv.DIST_L2,5,labelType=cv.DIST_LABEL_PIXEL)
    j,i=np.nonzero(mask)
    coord=np.zeros((int(ids.max())+1,2),dtype=np.int32)
    coord[ids[mask],0]=j
    coord[ids[mask],1]=i
    return dist,coord,ids
def rig(out, name, W,H,sources, composite):
    if name=="cook":
        feet=(454,2054)
        specs = [
            ("planted","",feet,0,0,(0,0)),
            ("legs","planted",(454,1790),1,.10,(0,0)),
            ("hem","planted",(446,1243),2,.21,(.65,.4)),
            ("upper","planted",(443,1096),3,.35,(1.5,1.0)),
            ("head","upper",(441,381),4,.49,(2.3,1.25)),
            ("arm_left","upper",(176,474),5,.63,(2.8,1.35)),
            ("arm_right","upper",(697,478),6,.64,(2.8,1.35)),
            ("hands","upper",(441,808),7,.68,(2.8,1.35)),
        ]
        ref="res://assets/textures/characters/cook/cook_albedo.png"
        header='[gd_resource type="Resource" script_class="SpriteRigDef" format=3 uid="uid://du2r2sux5okwc"]'
        display="Кухарка"
    else:
        feet=(928,1997)
        specs = [
            ("planted","",feet,0,0,(0,0)),
            ("legs","planted",(1015,1035),1,.12,(.35,.2)),
            ("torso","planted",(1054,975),2,.31,(.75,.65)),
            ("head","torso",(1066,656),3,.49,(2.0,1.1)),
            ("arm_left","torso",(916,530),4,.60,(1.9,1.0)),
            ("staff","planted",(1045,1982),5,.61,(0,0)),
        ]
        ref="res://assets/textures/characters/watchman/watchman_hooded.png"
        header='[gd_resource type="Resource" script_class="SpriteRigDef" format=3]'
        display="Сторож"
    text=[header,'','[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]','[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]','']
    for k,parent,p,z,depth,parallax in specs:
        text += [f'[sub_resource type="Resource" id="{k}"]','script = ExtResource("2")',f'key = "{k}"',f'node_name = "{k.title().replace("_","")}"']
        if parent: text += [f'parent = "{parent}"']
        text += [f'pivot = Vector2{p}',f'z_index = {z}',f'parallax = Vector2{parallax}',f'depth = {depth}']
        if k in sources:
            res=f'res://assets/textures/characters/{name}/sliced/rig_v2'
            text += [f'texture_path = "{res}/{k}.png"',f'normal_path = "{res}/normals/{k}_n.png"']
        text.append("")
    text += ["[resource]",'script = ExtResource("1")',f'id = "{name}"',f'display_name = "{display}"',f'canvas_size = Vector2i({W}, {H})',f'feet_pivot = Vector2{feet}',f'ground_pivot = Vector2{feet}',
             'layers = Array[ExtResource("2")]([' + ", ".join(f'SubResource("{a[0]}")' for a in specs) + '])', f'reference_texture = "{ref}"',f'composite_normal = "{composite}"','']
    (out/f"{name}.rig.tres").write_text("\n".join(text),encoding="utf-8")
def import_preset_png(p,normal=False,mipmap=True,compress=0):
    q=p.with_suffix(p.suffix+".import")
    if q.exists():
        return
    q.write_text(f'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode={compress}\ncompress/normal_map={1 if normal else 0}\nmipmaps/generate={str(mipmap).lower()}\nprocess/fix_alpha_border={str(not normal).lower()}\n',encoding='utf-8')
def each(P,D,V,name):
    tex=P/'assets/textures/characters'/name
    prefix='Gemini_Generated_Image_136675f44a7a8eaf'
    if name=="cook":
        ref=tex/'cook_albedo.png'
        eyes=tex/'cook_material_rgba.png'
        i=[D/f'{x}.png' for x in [1797647498774,1797647502888,1797647508768,1797647513045,1797647525472]]
        i += [tex/'sliced/nano_cook_head.png',tex/'sliced/nano_cook_hands.png']
        match=[('head',i[0],[[1,0,-440],[0,1,-26]]),('upper',i[1],[[1,0,-440],[0,1,-26]]),('arms',i[2],[[1,0,-440],[0,1,-26]]),
               ('hem',i[3],[[1,0,-440],[0,1,-26]]),('legs',i[4],[[1,0,-440],[0,1,-26]]),
               ('nano_head',i[5],[[1.164,.002,202.536],[-.002,1.164,45.105]]),('hands',i[6],[[1.168,.001,303.151],[-.001,1.168,708.172]])]
        width={"legs":34,"hem":45,"upper":52,"head":20,"arm_left":24,"arm_right":24,"hands":16}
        normal_res="res://assets/textures/characters/cook/cook_normal.png"
    else:
        ref=tex/'watchman_hooded.png'
        eyes=tex/'watchman_hooded_mask.png'
        i=[D/(prefix+x+'.png') for x in ['', ' 2',' 3',' 4',' 5']]
        i+=[tex/'sliced/nano_watchman_lantern_arm.png']
        match=[(k,p,[[1,0,0],[0,1,0]]) for k,p in zip(['legs','torso','staff','arm_left','head'],i[:5])]
        match += [('nano_lantern',i[5],[[1.879,-.001,488.617],[.001,1.879,528.215]])]
        width={"legs":65,"torso":57,"head":35,"arm_left":38,"staff":29}
        normal_res="res://assets/textures/characters/watchman/watchman_hooded_n.png"
    real=read(ref); H,W=real.shape[:2]
    A=real[...,3]
    F=np.array(Image.open(eyes).convert('RGBA').resize((W,H),Image.Resampling.BILINEAR))
    dims=(W,H)
    mats={}
    raw={}
    for k,p,rows in match:
        src=read(p)
        if rows in ([[1,0,-440],[0,1,-26]],[[1,0,0],[0,1,0]]):
            src=src[-rows[1][2]:-rows[1][2]+H,-rows[0][2]:-rows[0][2]+W,:].copy()
            assert src.shape == real.shape
        else:
            src=affine(src,rows,dims)
        raw[k]=src
        mats[k]={"file":p.name,"reference_affine":rows,"sha256":source_hash(p)}
    y,x=np.ogrid[:H,:W]
    # Rig-specific semantic ownership gates. Thin collar/cuff edges are from
    # the untouched painting, not inferred from a repainted cutout's color.
    if name=='cook':
        arms=raw.pop('arms')
        raw['arm_left']=arms.copy(); raw['arm_right']=arms.copy()
        raw['arm_left'][...,3] *= np.uint8(x<=463)
        raw['arm_right'][...,3] *= np.uint8(x>=422)
        cut_head=raw['head'].copy()
        head_or_neck=(y<374)|((dilation(F[...,3]>110,5))&(y<493)&(y>=365))
        cut_head[...,3] *= np.uint8(head_or_neck)
        raw['head']=cut_head
        n=raw.pop('nano_head')
        add=(n[...,3]>128)&(y<373)&(raw['head'][...,3]<100)
        raw['head'][add]=n[add]
    else:
        n=raw.pop('nano_lantern')
        add=(n[...,3]>128)&(x<755)&(raw['arm_left'][...,3]<100)
        raw['arm_left'][add]=n[add]
    keys=list(width)
    # Layer owner is the frontmost registered source matching the reference.
    # Where its hidden fill has different colors, yield to the real foreground.
    # Missing slivers are assigned to a neighboring joint, never painted over.
    owner = np.zeros_like(A,dtype=np.uint8)
    ref_rgb = real[...,:3].astype(np.int16)
    masks={k:primary_mask(raw[k][...,3]) for k in keys}
    if name == 'cook':
        # The supplied skirt continues far up beneath the shirt. Only the
        # original bright blouse hem decides the visible seam; otherwise
        # similar dark artwork can assign fragments of the shirt to the skirt.
        luminance = np.mean(real[...,:3], axis=-1)
        trim = (A > 190) & (luminance > 145) & (y >= 985) & (y <= 1178)
        bottoms = np.max(np.where(trim, y, -1), axis=0)
        anchored = np.flatnonzero(bottoms > 0)
        assert anchored.size > 400, 'original blouse trim could not be located'
        hem_edge = np.interp(np.arange(W), anchored, bottoms[anchored])
        masks['hem'] &= (y > hem_edge[None, :] - 1)
        masks['upper'] &= (y <= hem_edge[None, :] + 3)
    winner=np.full(A.shape,np.float32(1e6))
    for j,k in enumerate(keys,1):
        m=masks[k]
        source=raw[k]
        color=np.mean(np.abs(source[...,:3].astype(np.int16)-ref_rgb),axis=-1,dtype=np.float32)
        score=color-np.float32(j*.42)
        # Keep collar and lower cloak seams on continuous cloth at rest.
        if name=='cook' and k in ('arm_left','arm_right'):
            score-=np.float32(4)
        if name=='cook' and k=='hands':
            score-=np.float32(8)
        if name=='watchman' and k in ('head','arm_left','staff'):
            score-=np.float32(4)
        if name=='watchman' and k=='legs':
            score+=np.where(y<965,7.0,0.0).astype(np.float32)
        wins=(A>0)&m&(score<winner)
        winner[wins]=score[wins]
        owner[wins]=j
    if name == 'cook':
        # The existing Nano cut is registered against the original hand/cuff
        # linework. Keep it rigid instead of interleaving tiny sleeve islands.
        owner[(A > 0) & masks['hands']] = keys.index('hands') + 1
    # Small disconnected match crumbs are reassigned to the closest stable
    # source. This removes stray isolated pixels from the generative masks.
    for j,k in enumerate(keys,1):
        m=owner==j
        n,ids,sta,_=cv.connectedComponentsWithStats(np.uint8(m),connectivity=8)
        keep=sta[:,cv.CC_STAT_AREA]>=35
        keep[0]=False
        owner[m & ~keep[ids]]=0
    dist,coord,ids=nearest(owner>0)
    missing=(owner==0)&(A>0)
    missing_gt100=missing & (A>100); max_dist=float(dist[missing_gt100].max()) if missing_gt100.any() else 0.0
    j,i=coord[ids[missing]].T
    owner[missing]=owner[j,i]
    target=P/f'assets/textures/characters/{name}/sliced/rig_v2'
    norm_dir=target/'normals'
    comp=Image.new('RGBA',dims)
    is_opaque=A==255
    # For opaque covered interior pixels only, extend each lower layer beneath
    # the owner. Reuse supplied hidden underpainting where present; otherwise
    # continue the immediately adjacent author paint for at most a few pixels.
    # Protect the real silhouette and feet against ghost overhangs.
    pure=cv.erode(np.uint8(A >= 242 if name == 'cook' else is_opaque),np.ones((3,3),np.uint8))>0
    generated=[]
    for j,k in enumerate(keys,1):
        foreground=owner==j
        im=np.zeros_like(real)
        im[foreground]=real[foreground]
        dist,coord,ids=nearest(foreground)
        backed=pure & (owner>j) & (dist<width[k])
        if k in ('upper','torso'):
            # Both supplied torso fills explicitly extend behind the arms.
            # Keep their complete inpaint, including fabric and buttons where
            # the matching source pixels would be the obscuring forearms.
            raw_support = primary_mask(raw[k][...,3])
            backed |= pure & (owner > j) & raw_support
        else:
            raw_support = primary_mask(raw[k][...,3])
        genuine=backed & raw_support & (raw[k][...,3]>135)
        im[genuine]=raw[k][genuine]
        im[...,3][genuine]=255
        fallback=backed & ~genuine & (dist <= min(width[k], 26))
        ji=coord[ids[fallback]]
        im[fallback]=real[ji[:,0],ji[:,1]]
        im[...,3][fallback]=255
        if name == 'cook':
            # Authored interior cloth has patches with alpha 253/254. A
            # strict A=255 overlap gate punches through at moving seams.
            # Add one same-pigment underlap, then solve source-over alpha
            # analytically so the original composite remains byte-exact.
            inside_partial = ~is_opaque & (A > 0)
            lower = np.asarray(comp)[...,3]
            extra = (genuine | fallback) & inside_partial
            repeated = extra & (lower != 0)
            im[repeated] = 0
            extra &= ~repeated
            im[extra,:3] = real[extra,:3]
            im[extra,3] = np.minimum(A[extra]-10, 224)
            effective = foreground & inside_partial & (lower > 0)
            top = (A[effective].astype(np.float32) - lower[effective]) * 255 / (255 - lower[effective])
            im[effective,3] = np.round(top).astype(np.uint8)

        # Avoid placing a foot/shoe's silhouette over the new skirt; only
        # hidden-underlap contributions may extend into the next part.
        im[im[...,3]==0]=0
        png(target/f'{k}.png',im)
        import_preset_png(target/f'{k}.png')
        # Layer tangent normals are generated from painted luminance and
        # silhouette volume. The original composite normals provide fallback.
        resized=Image.fromarray(im).resize((max(1,W//2),max(1,H//2)),Image.Resampling.LANCZOS)
        p=np.asarray(resized,dtype=np.float32)/255
        alpha=p[...,3]
        lum=p[...,0]*.299+p[...,1]*.587+p[...,2]*.114
        bevel=cv.GaussianBlur(alpha,(0,0),7)
        lum_blur=cv.GaussianBlur(lum*alpha,(0,0),2.6)
        height=bevel*.76+lum_blur*bevel*.24
        gy,gx=np.gradient(height)
        nz=np.ones_like(gx); nx=-gx*6.4; ny=-gy*6.4
        length=np.sqrt(nx*nx+ny*ny+nz*nz)
        normal=np.clip((np.stack((nx,ny,nz),axis=-1)/length[...,None]*.5+.5)*255+.5,0,255).astype(np.uint8)
        npng=norm_dir/f'{k}_n.png'
        png(npng,normal)
        import_preset_png(npng,normal=True)
        comp.alpha_composite(Image.fromarray(im))
        generated.append({"key":k,"owner_pixels":int(foreground.sum()),"raw_inpaint_underlap":int(genuine.sum()),"edge_extension_underlap":int(fallback.sum()),"bbox":tuple(Image.fromarray(im).getbbox())})
    # Common finish mask convention R=skin, G=accent, B=cloth, A=hair.
    masks_out=np.zeros_like(real)
    if name=='cook':
        masks_out[...]=F[...,[3,1,0,2]]
    else:
        masks_out[...]=F[...,[3,1,0,2]]
        # Do not let the long painted staff be interpreted as hair in the
        # common finish. The staff remains a separately relief-lit layer.
        masks_out[...,3]=0
    masks_out[A==0]=0
    mask_png=target/'surface_masks.png'
    png(mask_png,masks_out)
    import_preset_png(mask_png)
    merged=np.array(comp)
    visible=A>0
    delta=np.abs(merged.astype(np.int16)-real.astype(np.int16))
    assert np.array_equal(merged[...,3],A), f"{name}: alpha mismatch"
    assert np.array_equal(merged[visible],real[visible]), f"{name}: visible artwork mismatch"
    assert np.all(merged[~visible]==0)
    # Exact live-rest composite and color-coded owner map (diagnostics).
    debug=np.zeros_like(real)
    colors=np.array([[0,0,0,0],[60,155,216,255],[137,84,217,255],[35,206,151,255],[244,158,53,255],[237,86,118,255],[240,218,87,255],[219,233,238,255]],dtype=np.uint8)
    debug[:]=colors[owner]
    debug[...,3]=A
    png(V/f'{name}-rest-composite.png',merged)
    png(V/f'{name}-ownership.png',debug)
    png(V/f'{name}-rest-diff.png',np.where(visible[...,None],delta,0).astype(np.uint8))
    # 3x2 actual layer preview, using reference silhouettes in the first cell.
    sheet=Image.new('RGB',(960,395*((3+len(keys)+3)//4)),'#35383e'); draw=ImageDraw.Draw(sheet)
    for k in range(3+len(keys)):
        if k==0: img=Image.fromarray(real); label='Author'
        elif k==1: img=Image.fromarray(merged); label='New exact rest composite'
        elif k==2: img=Image.fromarray(debug); label='Articulation ownership'
        elif k-3<len(keys): label=keys[k-3]; img=Image.open(target/f'{label}.png')
        else: continue
        img=img.crop(Image.fromarray(real).getbbox()); img.thumbnail((230,358))
        cx=(k%4)*240; cy=(k//4)*395
        sheet.paste(img,(cx+(240-img.width)//2,cy+(370-img.height)//2),img)
        draw.text((cx+8,cy+372),label,fill='white')
    sheet.save(V/f'{name}-composite-review.jpg',quality=95)
    report={
        'reference':ref.name,'reference_sha256':source_hash(ref),'out_canvas':[W,H],
        'registered_sources':mats,'layer_reports':generated,
        'visible_pixels':int(visible.sum()),'visible_rgb_mismatches':0,
        'alpha_mismatches':0,'uncovered_pixels':0,'miss_before_edge_fill_opaque':int(missing_gt100.sum()),'max_edge_fill_distance_px':max_dist,
    }
    (V/f'{name}-report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
    print(name,json.dumps(report))
    rig(P/'scenes/characters'/name,name,W,H,keys,normal_res)
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--downloads',type=Path,required=True)
    parser.add_argument('--project',type=Path,required=True)
    parser.add_argument('--proof',type=Path,required=True)
    args=parser.parse_args()
    args.proof.mkdir(parents=True,exist_ok=True)
    cv.setNumThreads(1)
    for n in ('cook','watchman'): each(args.project,args.downloads,args.proof,n)
if __name__=='__main__': main()
