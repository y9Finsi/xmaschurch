"""Rebuild the Snow Road shadow rigs from the full-size illustrated source plates.
Run with Python 3, numpy and Pillow from any directory. No palette or pixel filter."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
from collections import defaultdict
def pieces(a):
 arr=np.asarray(a)
 if arr.ndim==3:arr=arr[:,:,3]
 fg=arr>110
 h,w=fg.shape; last=[];parents={};runs=[];i=0
 def root(x):
  while parents[x]!=x: parents[x]=parents[parents[x]];x=parents[x]
  return x
 for y in range(h):
  r=np.flatnonzero(np.diff(np.r_[0,fg[y],0])); rr=[];j=0
  for x,e in zip(r[::2],r[1::2]):
   x,e=int(x),int(e)
   while j<len(last) and last[j][1]<x:j+=1
   k=j;ov=[]
   while k<len(last) and last[k][0]<=e:
    ov.append(root(last[k][2]));k+=1
   if ov: key=ov[0];[parents.__setitem__(u,key) for u in ov[1:] if u!=key]
   else:i+=1;key=i;parents[i]=i
   rr.append((x,e,key));runs.append((y,x,e,key))
  last=rr
 by=defaultdict(list)
 for y,x,e,k in runs:by[root(k)].append((y,x,e))
 return sorted(by.values(),key=lambda rs:sum(e-x for y,x,e in rs),reverse=True)
def bbox(rs):return min(x for y,x,e in rs), min(y for y,x,e in rs), max(e for y,x,e in rs),max(y for y,x,e in rs)+1

import tempfile
import os
os.chdir(Path(__file__).resolve().parents[2])
R=Path('assets/dream3/shadow_cast')
_tmp=tempfile.TemporaryDirectory(prefix='d3cast-')
P=Path(_tmp.name)
sets={'childhood': ['mother', 'father_floor', 'boy_ground', 'father_push'], 'courting': ['young_stand', 'young_tea', 'liza_camera', 'hero_listen'], 'family': ['father_carry', 'girl_glass', 'swing_boy', 'girl_home'], 'grief': ['son_down', 'son_up', 'guest_woman', 'guest_man'], 'garage': ['friend_cap', 'friend_curls', 'hero_seat', 'hero_lying'], 'funeral': ['guest_cap', 'guest_scarf', 'guest_jacket', 'guest_braid']}
def isolate(im,rs):
 x0,y0,x1,y1=bbox(rs);x0=max(0,x0-4);x1=min(im.width,x1+4);y0=max(0,y0-4);y1=min(im.height,y1+4)
 a=np.zeros((y1-y0,x1-x0),np.uint8)
 for y,x,e in rs:a[y-y0,x-x0:e-x0]=255
 im=im.crop((x0,y0,x1,y1));im.putalpha(ImageChops.darker(im.getchannel('A'),Image.fromarray(a).filter(ImageFilter.MaxFilter(7))));return im

for g,names in sets.items():
 im=Image.open(R/'sources'/(g+'.png')).convert('RGBA');rr=pieces(im)
 assert len(rr)>=4
 for n,cs in zip(names,sorted(rr[:4],key=lambda c:bbox(c)[0])): isolate(im,cs).save(P/(n+'.png'))
for n in ['liza_arms','liza_neutral','liza_seat']:
 im=Image.open(R/'sources'/(n+'.png')).convert('RGBA');isolate(im,pieces(im)[0]).save(P/(n+'.png'))
H={'mother': 1.66, 'father_floor': 1.07, 'boy_ground': 0.61, 'father_push': 1.75, 'young_stand': 1.71, 'young_tea': 1.23, 'father_carry': 1.83, 'girl_glass': 0.99, 'swing_boy': 0.89, 'son_down': 1.02, 'son_up': 1.16, 'guest_woman': 1.56, 'guest_man': 1.69, 'friend_cap': 1.67, 'friend_curls': 1.76, 'hero_seat': 1.13, 'hero_lying': 0.55, 'liza_arms': 1.66, 'liza_neutral': 1.66, 'liza_seat': 1.22, 'liza_camera': 1.66, 'guest_scarf': 1.59, 'guest_cap': 1.74, 'guest_jacket': 1.66, 'guest_braid': 1.62, 'girl_home': 0.99, 'hero_listen': 1.22}
spec={'mother': (0.46, 0.158, 0.49, 0.18, 0.62, 0.205, 0.74, 0.305, 0.925, 0.24), 'father_push': (0.54, 0.153, 0.35, 0.17, 0.47, 0.218, 0.6, 0.39, 0.92, 0.33), 'father_floor': (0.598, 0.243, 0.38, 0.26, 0.52, 0.27, 0.51, 0.43, 0.8, 0.43), 'boy_ground': (0.527, 0.374, 0.44, 0.36, 0.63, 0.41, 0.62, 0.64, 0.68, 0.81), 'young_stand': (0.45, 0.158, 0.39, 0.17, 0.5, 0.22, 0.59, 0.37, 0.92, 0.33), 'young_tea': (0.53, 0.18, 0.41, 0.21, 0.67, 0.24, 0.75, 0.46, 0.56, 0.47), 'father_carry': (0.36, 0.143, 0.31, 0.15, 0.25, 0.23, 0.15, 0.38, 0.49, 0.414), 'girl_glass': (0.5, 0.21, 0.63, 0.22, 0.68, 0.25, 0.79, 0.352, 0.885, 0.218), 'swing_boy': (0.49, 0.24, 0.59, 0.26, 0.66, 0.28, 0.72, 0.38, 0.88, 0.248), 'son_down': (0.39, 0.342, 0.39, 0.37, 0.48, 0.35, 0.36, 0.59, 0.105, 0.902), 'son_up': (0.39, 0.196, 0.31, 0.22, 0.53, 0.27, 0.68, 0.39, 0.915, 0.289), 'guest_woman': (0.61, 0.177, 0.52, 0.19, 0.71, 0.21, 0.79, 0.35, 0.65, 0.17), 'guest_man': (0.422, 0.173, 0.54, 0.2, 0.7, 0.22, 0.75, 0.4, 0.49, 0.44), 'guest_cap': (0.63, 0.179, 0.58, 0.2, 0.67, 0.22, 0.7, 0.41, 0.45, 0.45), 'guest_scarf': (0.61, 0.193, 0.56, 0.22, 0.65, 0.23, 0.77, 0.36, 0.59, 0.24), 'guest_jacket': (0.52, 0.175, 0.5, 0.2, 0.31, 0.22, 0.31, 0.4, 0.52, 0.293), 'guest_braid': (0.62, 0.192, 0.56, 0.22, 0.67, 0.23, 0.79, 0.39, 0.59, 0.32), 'friend_cap': (0.385, 0.169, 0.39, 0.185, 0.54, 0.24, 0.65, 0.34, 0.9, 0.234), 'friend_curls': (0.79, 0.175, 0.44, 0.2, 0.64, 0.22, 0.58, 0.4, 0.39, 0.52), 'hero_seat': (0.68, 0.261, 0.43, 0.28, 0.7, 0.28, 0.85, 0.44, 0.73, 0.23), 'hero_lying': (0.796, 0.59, 0.29, 0.51, 0.64, 0.32, 0.73, 0.67, 0.91, 0.68), 'liza_arms': (0.53, 0.147, 0.46, 0.17, 0.76, 0.21, 0.95, 0.32, 0.7, 0.385), 'liza_neutral': (0.5, 0.148, 0.74, 0.178, 0.18, 0.21, 0.11, 0.36, 0.09, 0.54), 'liza_seat': (0.5, 0.214, 0.53, 0.22, 0.62, 0.27, 0.66, 0.422, 0.37, 0.44), 'liza_camera': (0.59, 0.16, 0.55, 0.17, 0.71, 0.23, 0.83, 0.31, 0.44, 0.165), 'hero_listen': (0.61, 0.255, 0.42, 0.26, 0.7, 0.27, 0.81, 0.48, 0.63, 0.57), 'girl_home': (0.53, 0.2, 0.66, 0.2, 0.7, 0.26, 0.78, 0.43, 0.53, 0.49)}
def heal(lay,mask,alpha,rad=1):
 m=Image.fromarray(np.uint8(mask)*255).filter(ImageFilter.MaxFilter(1+2*rad))
 a=np.minimum(np.asarray(m),np.asarray(alpha));v=np.array(lay);v[:,:,3]=a;v[a==0,:3]=0;return Image.fromarray(v)
def strv(x,y):return f'Vector2({x:.3f}, {y:.3f})'
for p in sorted(P.glob('*.png')):
 n=p.stem;d=R/n;d.mkdir(parents=True,exist_ok=True);srcim=Image.open(p).convert('RGBA');scale=min(1.,1024/max(srcim.size))
 if scale<1.:srcim=srcim.resize(tuple(max(1,round(v*scale)) for v in srcim.size),Image.Resampling.LANCZOS)
 im=Image.new('RGBA',(srcim.width+8,srcim.height+8));im.alpha_composite(srcim,(4,4));im.save(d/'drawing.png');w,h=im.size;X,Y=np.meshgrid((np.arange(w)-4)/max(1,w-8),(np.arange(h)-4)/max(1,h-8))
 x,y,hw,hd,sx,sy,ex,ey,wx,wy=spec[n]
 head=((X-x)/(hw*.61))**2+((Y-y+hd*.51)/(hd*.58))**2<1
 # Preserve upper hair, hats and features. For two people joined on the same painting, child stays in torso layer with father's supporting hand.
 head=head|((Y<y-hd*.20)&(np.abs(X-x)<hw*.48))
 def band(x1,y1,x2,y2,r):
  dx=(X-x1)*(w-8);dy=(Y-y1)*(h-8);u=(x2-x1)*(w-8);v=(y2-y1)*(h-8);t=np.clip((dx*u+dy*v)/max(.01,u*u+v*v),0,1)
  return ((dx-u*t)**2+(dy-v*t)**2)**.5<r*(h-8)
 arm=band(sx,sy,ex,ey,.049)|band(ex,ey,wx,wy,.047)
 if n in ['son_down','son_up','hero_lying']:arm=band(sx,sy,ex,ey,.061)|band(ex,ey,wx,wy,.058)
 legstart=.52 if n in ['hero_lying','father_floor','young_tea','boy_ground','son_up','son_down','hero_seat','liza_seat'] else .51
 legs=(Y>legstart)
 arm&=~head;legs&=~(arm|head)
 mask={'legs':legs,'torso':~(legs|arm|head),'head':head,'arm_right':arm}
 ar=np.asarray(im); luma=ar[:,:,:3]@np.array([.23,.59,.18]);lum=np.asarray(Image.fromarray(np.uint8(luma)).filter(ImageFilter.GaussianBlur(1.45))).astype(float)/255
 shape=np.asarray(im.getchannel('A').filter(ImageFilter.GaussianBlur(2.7))).astype(float)/255;dy,dx=np.gradient(shape*.57+lum*.23);nv=np.stack((-dx*1.38,dy*1.38,np.ones_like(dx)),2);nv/=np.linalg.norm(nv,axis=2,keepdims=True);Image.fromarray(np.uint8((nv*.5+.5)*255)).save(d/'normal.png')
 piv={'legs':(.50,1.),'torso':(.50,legstart+.025),'head':(x,y),'arm_right':(sx,sy)}
 prefix='res://'+d.as_posix()+'/'
 text='[gd_resource type="Resource" script_class="SpriteRigDef" load_steps=8 format=3]\n[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]\n[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]\n[ext_resource type="Resource" path="res://scenes/dreams/snow_road/memory_ink.tres" id="3"]\n'
 for i,(k,m) in enumerate(mask.items()):
  # Extend data at shared seams BY ONE native texel. Rest reconstruction is identical to reference.
  layer=heal(im,m,im.getchannel('A'),max(2,round((h-8)*.007)));layer.save(d/(k+'.png'));px,py=piv[k];parent={'legs':'','torso':'legs','head':'torso','arm_right':'torso'}[k]
  text+=f'\n[sub_resource type="Resource" id="{k}"]\nscript = ExtResource("2")\nkey = "{k}"\nparent = "{parent}"\npivot = '+strv(4+px*(w-8),4+py*(h-8))+f'\nz_index = {i}\ndepth = {i*.05:.2f}\ntexture_path = "{prefix}{k}.png"\nnormal_path = "{prefix}normal.png"\n'
 text+=f'\n[resource]\nscript = ExtResource("1")\nid = "{n}"\ndisplay_name = "Сон 3: {n}"\nmotion_profile = ExtResource("3")\nmetadata/texels_per_m = {(h-8)/H[n]:.5f}\ncanvas_size = Vector2i({w}, {h})\nfeet_pivot = '+strv(w/2,h-4)+f'\nground_pivot = '+strv(w/2,h-4)+f'\ncomposite_normal = "{prefix}normal.png"\nreference_texture = "{prefix}drawing.png"\nlayers = Array[ExtResource("2")](['+', '.join('SubResource("'+k+'")' for k in mask)+'])\n'
 (d/(n+'.rig.tres')).write_text(text)

# The same material as Liza reads these auxiliary fields without editing source colour.
import runpy
runpy.run_path(str(Path(__file__).with_name("build_paint_volume.py")))
