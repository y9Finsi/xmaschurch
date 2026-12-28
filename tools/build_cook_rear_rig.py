#!/usr/bin/env python3
"""Separate the authored rear painting into seven actual bones; no new art."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
import cv2 as cv
from build_cook_watchman_rigs import nearest,png,import_preset_png
ROOT=Path(__file__).resolve().parents[1]
src=ROOT/'assets/textures/characters/cook/cook_rear_albedo.png'
out=ROOT/'assets/textures/characters/cook/sliced/rear_v2'
ref=np.array(Image.open(src).convert('RGBA')); H,W=ref.shape[:2]; assert (W,H)==(346,920)
alpha=ref[...,3]; solid=alpha>0
y,x=np.ogrid[:H,:W]
def polygon(points):
    m=np.zeros((H,W),np.uint8);cv.fillPoly(m,[np.array(points,np.int32)],1);return m>0
keys=['leg_left','leg_right','hem','torso','head','arm_left','arm_right']
owner=np.full(alpha.shape,3,np.int8)
bottom=np.interp(np.arange(W),[0,25,80,170,250,302,345],[773,755,770,777,776,761,773])[None,:]
top=np.interp(np.arange(W),[0,24,76,125,170,225,270,296,345],[480,480,500,509,510,507,493,481,481])[None,:]
owner[y>=bottom]=1;owner[(owner==1)&(x<174)]=0
owner[(y>=top)&(y<bottom)]=2
owner[polygon([(0,0),(345,0),(345,167),(232,167),(210,175),(184,174),(162,166),(120,166),(74,161),(0,165)])]=4
owner[polygon([(0,195),(85,195),(62,215),(58,245),(58,292),(65,323),(58,348),(47,378),(0,395)])]=5
owner[polygon([(263,205),(345,205),(345,367),(300,368),(272,345),(246,301),(243,273),(252,240)])]=6
owner[~solid]=-1; comp=Image.new('RGBA',(W,H))
pure=cv.erode(np.uint8(alpha>=242),np.ones((3,3),np.uint8))>0
full=[]
def normals(im,path):
    a=im[...,3].astype(np.float32)/255;lum=im[...,:3].astype(np.float32).mean(-1)/255
    h=cv.GaussianBlur(a,(0,0),3.7)*(.76+.24*cv.GaussianBlur(lum*a,(0,0),1.6))
    gy,gx=np.gradient(h);n=np.stack([-gx*4.5,-gy*4.5,np.ones_like(h)],-1);n/=np.linalg.norm(n,axis=-1,keepdims=True)
    png(path,np.uint8(np.clip((n*.5+.5)*255+.5,0,255)));import_preset_png(path,True)
for idx,k in enumerate(keys):
    f=owner==idx;im=np.zeros_like(ref);im[f]=ref[f]
    dist,coord,ids=nearest(f);extra=pure&(owner>idx)&(dist<15)
    lower=np.asarray(comp)[...,3];partial=alpha<255;extra&=~(partial&(lower!=0))
    j=coord[ids[extra]];im[extra]=ref[j[:,0],j[:,1]];im[extra,3]=255
    ep=extra&partial;im[ep,:3]=ref[ep,:3];im[ep,3]=np.minimum(alpha[ep]-10,224)
    tp=f&partial&(lower!=0);im[tp,3]=np.round((alpha[tp].astype(np.float32)-lower[tp])*255/(255-lower[tp])).astype(np.uint8)
    comp.alpha_composite(Image.fromarray(im));double=np.repeat(np.repeat(im,2,axis=0),2,axis=1)
    p=out/f'{k}.png';png(p,double);import_preset_png(p);normals(im,out/'normals'/f'{k}_n.png');full.append(double)
merged=np.asarray(comp);assert np.array_equal(merged[solid],ref[solid]);assert np.array_equal(merged[...,3],alpha)
m=np.zeros_like(ref);m[...,2]=np.uint8(solid & (owner!=4))*255
m[...,3]=np.uint8(solid & (owner==4)&(ref[...,:3].mean(-1)>90))*255
m[...,0]=np.uint8(solid&(owner==4)&(ref[...,0].astype(int)>ref[...,2].astype(int)+20))*255
p=out/'surface_masks.png';png(p,m);import_preset_png(p);normals(ref,out/'normals/composite_n.png')
spec=[('planted','',(173,920),0,.0),('leg_left','planted',(132,777),1,.10),('leg_right','planted',(203,777),2,.11),('hem','planted',(167,490),3,.25),('torso','planted',(167,487),4,.34),('head','torso',(172,173),5,.41),('arm_left','torso',(66,212),6,.46),('arm_right','torso',(259,215),7,.46)]
def vec(p):return f'Vector2({p[0]*2}, {p[1]*2})'
base='res://assets/textures/characters/cook/sliced/rear_v2'
s=['[gd_resource type="Resource" script_class="SpriteRigDef" format=3]','','[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]','[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]','']
for k,parent,p,z,d in spec:
  s += [f'[sub_resource type="Resource" id="{k}"]','script = ExtResource("2")',f'key = "{k}"',f'node_name = "{k}"',f'parent = "{parent}"',f'pivot = {vec(p)}',f'z_index = {z}',f'depth = {d}']
  if k in keys:s += [f'texture_path = "{base}/{k}.png"',f'normal_path = "{base}/normals/{k}_n.png"']
  s.append('')
s += ['[resource]','script = ExtResource("1")','id = "cook_rear"','display_name = "Кухарка (спина)"','canvas_size = Vector2i(692, 1840)','feet_pivot = Vector2(346, 1840)','ground_pivot = Vector2(346, 1840)','layers = Array[ExtResource("2")](['+', '.join('SubResource("'+k+'")' for k,*_ in spec)+'])','reference_texture = "res://assets/textures/characters/cook/cook_rear_albedo.png"',f'composite_normal = "{base}/normals/composite_n.png"','']
(ROOT/'scenes/characters/cook/cook_rear.rig.tres').write_text('\n'.join(s))
s=Image.new('RGB',(960,640),'#3d4044');d=ImageDraw.Draw(s)
for i,img in enumerate([Image.fromarray(ref),comp]+[Image.fromarray(q) for q in full]):
 img.thumbnail((180,285));j=(i%5)*192;k=(i//5)*320;s.paste(img,(j+(192-img.width)//2,k),img);d.text((j+5,k+295),(['Reference','Exact rest']+keys)[i],fill='white')
s.save('/tmp/xmas-cook-watchman.KVcA8a/rear-review.jpg',quality=94)
print('Rear pixels exact:',int(solid.sum()),'0 RGBA mismatches; seven layers')
