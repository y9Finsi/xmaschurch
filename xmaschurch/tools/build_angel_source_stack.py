#!/usr/bin/env python3
"""Source-registered Angel/Angelessa paint carriers. Writes staging only.

Canonical full paintings supply visible RGB and silhouette. The user supplied
RGBA cels supply registration, ownership and hidden same-material pigment.
A visible contour is assigned to one carrier; foreign hidden outline copies
are replaced by nearby same-carrier interior, never by a new external drawing.
"""
import argparse,json,re,hashlib
from pathlib import Path
import numpy as np
from PIL import Image,ImageFilter
R=Path(__file__).resolve().parents[1]
D=Path.home()/'Downloads'
P=R/'assets/characters/angelessa_pilot'
A=R/'assets/characters/angel/rig'
S=R/'assets/textures/characters/angelessa'
ST=json.loads((A/'supplied_v3/supplied_provenance.json').read_text())
SE=json.loads((S/'authored_v3/source_provenance.json').read_text())
B=Image.Resampling.BICUBIC
POSES=['provided','crossed','thinking','hair_touch','opening','cheek']
ORDERS={
'provided':['wing_l','wing_r','hair_back','hair_side','legs','torso','arm_left','arm_right','head','hair','mouth'],
'crossed':['wing_l','wing_r','hair_back','legs','torso','arm_right','head','hair','arm_left','mouth'],
'thinking':['wing_l','wing_r','hair_back','legs','torso','arm_right','head','hair','arm_left','mouth'],
'hair_touch':['wing_l','wing_r','hair_back','legs','torso','arm_right','head','hair','arm_left','mouth'],
'opening':['wing_l','wing_r','hair_far','legs','foot','lap','torso','arm_right','arm_left','hair_back','head'],
'cheek':['wing_l','wing_r','hair_far','legs','foot','lap','torso','arm_right','arm_left','hair_back','head','neckline']}
SFILES={
'opening':('1797643903638.png','1797643905340.png','1797643906509.png','1797643907758.png','1797643908610.png','1797643909411.png'),
'cheek':('1797641846687.png','1797641798993.png','1797641810966.png','1797641807595.png','1797641798477.png','1797641847654.png')}
def clean(im):
 a=np.array(im.convert('RGBA'))
 a[a[...,3]<16]=0
 return a
def morph(mask,r,kind='max'):
 # Use separable finite box support rather than slow square Pillow MaxFilter.
 z=mask.copy()
 for axis in (0,1):
  src=z.copy();remaining=r;step=1
  while remaining>0:
   d=min(step,remaining)
   z |= np.roll(z,d,axis=axis)|np.roll(z,-d,axis=axis)
   remaining-=d;step*=2
  # all subjects are interior, clear wrapping fringe safely
  if axis==0: z[:r] |= src[:r];z[-r:] |=src[-r:]
 return z
def blur(a,r):
 return np.asarray(Image.fromarray(np.uint8(np.clip(a,0,1)*255)).filter(ImageFilter.GaussianBlur(r)),dtype=np.float32)/255
def smooth(a,b,x):
 q=np.clip((x-a)/(b-a),0,1);return q*q*(3-2*q)
def read_def(p):
 f=next((P/p).glob('*.tres'))
 blocks={}
 for part in re.split(r'(?=\[sub_resource|\[resource\])',f.read_text()):
  if '[sub_resource' in part:
   k=re.search(r'key = "([^"]+)"',part)[1]
   blocks[k]=part
 return f,blocks
def file_rgba(p,size=None):
 im=Image.open(p).convert('RGBA')
 if size and im.size!=size:im=im.resize(size,B)
 return clean(im)
def assert_hash(p,h): assert hashlib.sha256(p.read_bytes()).hexdigest()==h,p
def standing(p):
 full=A/'sources'/('idle.png' if p=='provided' else p+'.png')
 src=file_rgba(full);H,W=src.shape[:2]; sz=(W,H)
 ref,blocks=read_def(p); donor={};direct=set()
 for k,r in ST[p]['source_files'].items():
  f=D/r['file'];assert_hash(f,r['sha256']);donor[k]=file_rgba(f,sz);direct.add(k)
 # Alternate poses were supplied as changed parts only. Preserve same-pose
 # fallback for unsupplied components, never let this mask override a
 # matching fresh donor. Use a legacy complete wing where available.
 for k in ORDERS[p]:
  if k in direct or k=='hair_side':continue
  t=A/p/(k+'.png')
  if t.exists() and k in ('wing_l','wing_r'): donor[k]=file_rgba(t,sz)
  else:
   t=A/'sliced_v2'/p/(k+'.png')
   donor[k]=file_rgba(t,sz)
 if p=='provided':
  back=donor['hair_back'].copy();yy,xx=np.ogrid[:H,:W]
  side=(xx<520)&(yy>350)
  if p=='provided':side|=(xx>780)&(yy>490)&(yy<730)
  donor['hair_side']=back.copy();donor['hair_side'][~side]=0
  donor['hair_back']=back.copy();donor['hair_back'][side]=0
  direct.add('hair_side')
 return src,donor,direct,ref,blocks

def seated(p):
 data=SE[p];sx,sy,tx,ty=data['original_to_canvas'];sz=(1184,2064)
 for f,h in data['files_sha256'].items():assert_hash(D/f,h)
 def align(f):
  return clean(Image.open(D/f).convert('RGBA').transform(sz,Image.Transform.AFFINE,(1/(2*sx),0,-tx/sx,0,1/(2*sy),-ty/sy),B))
 src=align(data['visible_source']);ref,blocks=read_def(p);leg,head,hair,wing,arms,body=map(align,SFILES[p]);H,W=src.shape[:2];yy,xx=np.ogrid[:H,:W]
 if p=='cheek':
  # This supplied standalone cheek head was exported at about twice the
  # author drawing's scale. Register manually via crown/bandage/mouth/chin,
  # then robust RGB fit to overlapping source (median residual improved).
  hsx,hsy,htx,hty=.499,.499,441.4,-28.5
  mat=(1/(2*sx*hsx),0,(-tx/sx-htx)/hsx,0,1/(2*sy*hsy),(-ty/sy-hty)/hsy)
  head=clean(Image.open(D/SFILES[p][1]).convert('RGBA').transform(sz,Image.Transform.AFFINE,mat,B))
 def mask(a,m):
  b=a.copy();b[~np.broadcast_to(m,b.shape[:2])]=0;return b
 # Combined RGBA donors are intentional. The separation is by left/right
 # feather and anatomical joint, never by previous polygon ownership.
 if p=='opening':
  arm_cut=(xx<640) # both this pose's sleeves are welded to the same torso affine
  # Foreground left curl makes a real tip over the stationary lap. The
  # majority of both long locks lies behind the sleeves/body.
  tip=(xx<500)&(yy>840)
  waist=862+0.04*(xx-640)
  foot=(xx<475)&(yy>1495)
 else:
  # Raised near arm belongs to its left joint, folded far arm to right.
  # Both arms arrived in one alpha image. The previously established
  # anatomical arm labels disambiguate their connected elbow; their
  # rectangular boundaries are NOT copied into the donor silhouette.
  ll=file_rgba(S/'authored_v3'/p/'arm_left.png',sz)[...,3]
  rr=file_rgba(S/'authored_v3'/p/'arm_right.png',sz)[...,3]
  cut=660-np.clip((yy-580)/280,0,1)*145
  arm_cut=np.where((ll>40)|(rr>40),ll>=rr,xx<cut)
  tip=(xx<485)&(yy>930)
  waist=868+0.08*(xx-650)
  foot=(xx<405)&(yy>1390)
 # House all genuine behind-body hair in a separate draw slot that is a
 # CHILD of the existing hair_back joint with its identical pivot/motion.
 # The entire head donor (front fringe included) follows the head joint.
 donor={'wing_l':mask(wing,xx<W//2),'wing_r':mask(wing,xx>=W//2),
 'hair_far':mask(hair,~tip),'hair_back':mask(hair,tip),
 'head':head,'torso':mask(body,yy<waist),'lap':mask(body,yy>=waist),
 'legs':mask(leg,~foot),'foot':mask(leg,foot),
 'arm_left':mask(arms,arm_cut),'arm_right':mask(arms,~arm_cut)}
 if p=='cheek':
  # The author-supplied torso drawing contains the real collar. Its tiny
  # neckline is a child moving at the established existing pivot.
  neckline=file_rgba(S/'authored_v3'/p/'neckline.png',sz)[...,3]>25
  donor['neckline']=mask(body,neckline)
 # Source head and hair donor overlap: RGB parity resolves real pigment,
 # with ties favoring the head where the front fringe is attached.
 return src,donor,set(donor),ref,blocks

def waist_core(p,src,donor):
 if p in ('opening','cheek'):return np.zeros(src.shape[:2],bool)
 H,W=src.shape[:2];y,x=np.ogrid[:H,:W];rgb=src[...,:3].astype(np.int16);r,g,b=rgb.transpose(2,0,1)
 cx={'provided':636,'crossed':660,'thinking':674,'hair_touch':706}[p]
 cy=1130
 reg=(np.abs(x-cx)<235)&(y>cy-230)&(y<cy+180)&(src[...,3]>0)
 # Actual brown leather (not blonde hair / cool dress). A seed inside
 # the central corset selects its connected pigment component.
 brown=reg&(r-g>9)&(g-b>10)&((g-b)*3>=r-g)&(r-b>16)&(r>30)&(r<200)
 # The source's black border and little warm rim highlights are glued to
 # the same connected material, never separately to stationary legs.
 brown&=morph(donor['torso'][...,3]>45,14)
 allowed=morph(brown,5)&reg
 seed=brown&(np.abs(x-cx)<110)
 for _ in range(70):
  nxt=morph(seed,3)&allowed
  if np.array_equal(nxt,seed):break
  seed=nxt
 area=morph(seed,26)&reg
 # At the outer side, do not claim peach hair simply because it is
 # warm-colored. Only the actual dark leather edge / connected leather
 # pigment belongs to this torso.
 return (seed|(area&(rgb.max(2)<112)))&reg

def score_owner(p,src,donor,direct,order):
 H,W=src.shape[:2];solid=src[...,3]>0;sr=src[...,:3].astype(np.int16)
 ids={k:i+1 for i,k in enumerate(order)}
 best=np.full((H,W),1e5,np.float32);owner=np.zeros((H,W),np.uint8)
 # Match whole registered donor masks. The fine RGB mismatch within
 # a given material is not a segmentation boundary: prefer the coherent
 # upper carrier where it has credible support.
 for i,k in enumerate(order,1):
  d=donor[k];a=d[...,3];rgb=d[...,:3].astype(np.int16);delta=np.abs(rgb-sr)
  dist=delta.max(2).astype(np.float32)
  score=np.maximum(0,dist-38)*1.5+np.maximum(0,135-a.astype(np.float32))*.60-i*2.7
  if k not in direct:score+=9
  score[a<22]=1e5
  improve=solid&(score<best);best[improve]=score[improve];owner[improve]=i
 raw_owner=owner.copy()
 hot=(sr[...,0]-sr[...,2]>12)&(sr[...,0]>112)&solid
 dark=(sr.max(2)<100)&solid
 cold=(sr[...,2]>=sr[...,0]-5)&(sr[...,2]>115)&solid
 if p in ('opening','cheek'):
  # Front fringe and scalp are the uninterrupted original HEAD donor,
  # including the long little lock beside the eye and the collar curl.
  hd=donor['head'];hdelta=np.abs(hd[...,:3].astype(np.int16)-sr).max(2)
  take=(hd[...,3]>100)&(hdelta<100)&(hot|dark)
  owner[take]=ids['head']
  for k in ('hair_far','hair_back'):
   d=donor[k];dd=np.abs(d[...,:3].astype(np.int16)-sr).max(2)
   take=hot&(d[...,3]>94)&(dd<92)&~((hd[...,3]>100)&(hdelta<100))
   owner[take]=ids[k]
 else:
  # Source warming marks blonde/skin. A genuine hair cut wins if it
  # matches the painting; the frontal face donor wins its own skin.
  for k in [x for x in ('hair_back','hair_side','hair') if x in donor]:
   d=donor[k];dd=np.abs(d[...,:3].astype(np.int16)-sr).max(2);h=donor['head'];hd=np.abs(h[...,:3].astype(np.int16)-sr).max(2)
   take=hot&(d[...,3]>100)&(dd<75)&~((h[...,3]>100)&(hd+16<dd))
   owner[take]=ids[k]
  # Outer right lock descends behind the actual sleeve cap. The
  # cutout called front hair includes that behind-shoulder continuation.
  # Move its visible pigment to the SAME head-root back hair carrier.
  if 'hair' in direct and 'hair_back' in direct:
   yy,xx=np.ogrid[:H,:W]; side=(xx>780)&(yy>490)
   target='hair_side' if 'hair_side' in ids else 'hair_back'
   owner[side&(owner==ids['hair'])&(donor[target][...,3]>80)]=ids[target]
   # The outer free lock below the shoulder still belongs to rear hair,
   # not the fully duplicated front donor.
   rear=(xx>780)&(yy>650)&(donor['hair_back'][...,3]>100)
   owner[rear&(owner==ids['hair'])]=ids['hair_back']
 # In the seated paintings the hair at the crown/temples and the
 # collar curl is part of the continuous HEAD drawing. Use the complete
 # other hair donor to recover that front fringe where head alpha was
 # cropped too tightly. The split to the moving long length is below the
 # collar (at the physical departure from the head).
 if p in ('opening','cheek'):
  yy,xx=np.ogrid[:H,:W]
  upper=(yy<(550 if p=='opening' else 660))
  for k in ('hair_far','hair_back'):
   d=donor[k];dd=np.abs(d[...,:3].astype(np.int16)-sr).max(2)
   take=upper&solid&(d[...,3]>75)&(dd<92)&(hot|dark)
   take&=~np.isin(owner,[ids['arm_left'],ids['arm_right']])
   owner[take]=ids['head']
 # Prefer solid sleeve mask wherever actual painting shows blue cloth.
 for k in ('arm_left','arm_right'):
  d=donor[k];dd=np.abs(d[...,:3].astype(np.int16)-sr).max(2)
  take=cold&(d[...,3]>160)&(dd<60)&np.isin(owner,[ids['torso'],ids['hair_back']]+([ids['hair_far']] if 'hair_far' in ids else [ids['hair']]))
  owner[take]=ids[k]
 # Unsupplied garments are the archived SAME-pose source cut, whose
 # visible color exactly came from the author full drawing. Do not let a
 # partial direct wing/hair donor claim that source dress merely because
 # the cloth and feather happen to be close in color. Only this genuinely
 # missing donor uses the stored same-pose ownership support.
 if p not in ('opening','cheek') and 'legs' not in direct:
  yy,xx=np.ogrid[:H,:W];dp=donor['legs'];dd=np.abs(dp[...,:3].astype(np.int16)-sr).max(2)
  take=(yy>950)&solid&(((dp[...,3]>180)&(dd<30)&(cold|dark|hot))|((yy>1120)&(dp[...,3]>70)&(dd<48)&dark))
  owner[take]=ids['legs']
 # Regularize connected outlines. Width ~3–5 high-res pixels is enough
 # to eliminate tiny island owners while preserving real slender locks.
 for radius,threshold in ((3.2,.37),(5.5,.30),(8.2,.27)):
  weights=np.zeros((H,W),np.float32);win=owner.copy();ownweight=np.zeros((H,W),np.float32)
  for i,k in enumerate(order,1):
   w=blur(owner==i,radius)
   ownweight[owner==i]=w[owner==i]
   take=(w>weights);win[take]=i;weights[take]=w[take]
  replace=solid&(owner!=win)&(ownweight<threshold)&(weights>ownweight+.10)
  owner[replace]=win[replace]
 if p not in ('opening','cheek'):
  da=donor['torso'][...,3];dl=donor['legs'][...,3]
  # The entire same registered waist perimeter, including antialias and
  # light rim inside the single outline, belongs to the moving corset.
  shared=(da>45)&(dl>45)&morph(owner==ids['torso'],12)&solid
  owner[shared]=ids['torso']
  # Overlapping shoulder caps on torso/arm: arm owns the shoulder ink.
  for k in ('arm_left','arm_right'):
   d=donor[k];dd=np.max(np.abs(d[...,:3].astype(np.int16)-sr),2)
   match=dark&(d[...,3]>90)&(dd<58)&morph(owner==ids[k],7)&morph(owner==ids['torso'],7)
   owner[match]=ids[k]
  owner[solid&morph(donor['mouth'][...,3]>125,5)]=ids['mouth']
 else:
  for k in ('head','hair_back','hair_far'):
   d=donor[k];dd=np.max(np.abs(d[...,:3].astype(np.int16)-sr),2)
   take=dark&(d[...,3]>90)&(dd<75)&morph(owner==ids[k],7)
   take&=np.isin(owner,[ids['wing_l'],ids['wing_r'],ids['torso'],ids['lap']])
   owner[take]=ids[k]
 if p not in ('opening','cheek'):
  belt=waist_core(p,src,donor);owner[belt]=ids['torso']
 # A regularized sleeve or wing may not borrow a visible region from
 # a hair donor when its own input alpha is zero. Keep the actual initial
 # full-mask winner there, not the smeared majority.
 for k in ('wing_l','wing_r','arm_left','arm_right'):
  invalid=(owner==ids[k])&(donor[k][...,3]<22)&(raw_owner>0)&(raw_owner!=ids[k])
  owner[invalid]=raw_owner[invalid]
 miss=solid&(owner==0)
 for r in (2,4,8,16,32):
  if not miss.any():break
  winner=np.zeros((H,W),np.float32);nearowner=owner.copy()
  for i,k in enumerate(order,1):
   w=blur(owner==i,r)
   take=miss&(w>winner);nearowner[take]=i;winner[take]=w[take]
  owner[miss&(winner>0)]=nearowner[miss&(winner>0)];miss=solid&(owner==0)
 owner[miss]=ids['torso']
 print(p,'unmatched owner pixels',int(miss.sum()),'weak',int((solid&(best>55)).sum()),flush=True)
 return owner

def spread_rgb(seed,RGB,allowed,max_steps):
 """Same-carrier interior propagation only, for hidden foreign line support."""
 color=RGB.copy();filled=seed.copy()
 for _ in range(max_steps):
  if not (allowed&~filled).any():break
  old=filled.copy()
  for axis,delta in ((0,-1),(0,1),(1,-1),(1,1)):
   shifted=np.roll(old,delta,axis)
   take=allowed&~filled&shifted
   if axis==0:take[0 if delta>0 else -1,:]=False
   else:take[:,0 if delta>0 else -1]=False
   color[take]=np.roll(color,delta,axis)[take];filled[take]=True
 return color,filled

def parts_from(p,src,donor,order,owner):
 H,W=src.shape[:2];src_dark=src[...,:3].max(2)<100;parts={};ids={k:i+1 for i,k in enumerate(order)};belt=waist_core(p,src,donor)
 for i,k in enumerate(order,1):
  own=owner==i;dp=donor[k];da=dp[...,3];opaque=src[...,3]==255
  # Preserve real continuous donor material BELOW higher layers. It does
  # not have to be only a 6px contour fragment; hidden pigment is allowed
  # anywhere under an opaque part of the authored silhouette.
  higher=(owner>i)&opaque
  actual=higher&(da>104)
  if k in ('hair_back','hair_far','hair_side'):
   repeated=[ids['head']]
   actual&=~np.isin(owner,repeated)|morph(own,42)
  if k in ('wing_l','wing_r'):actual&=morph(own,65)
  if k not in ('hair_back','hair_far','hair_side','wing_l','wing_r'):
   actual&=morph(own,44)
  rawrgb=dp[...,:3].copy(); lowdark=rawrgb.max(2)<103
  delta=np.abs(rawrgb.astype(np.int16)-src[...,:3].astype(np.int16)).max(2)
  foreign=actual&lowdark&((delta<62)|src_dark)
  if k in ('hair_back','hair_far','hair_side','legs','lap','torso','head','arm_left','arm_right'):foreign|=actual&lowdark
  if k=='legs' and p not in ('opening','cheek'):
   warm=(rawrgb[...,0].astype(np.int16)-rawrgb[...,2].astype(np.int16)>13)
   foreign|=actual&belt&(warm|lowdark)
  if k in ('wing_l','wing_r'):foreign|=actual&(rawrgb[...,0].astype(np.int16)>rawrgb[...,2].astype(np.int16)+13)
  patch=np.zeros_like(src);patch[own]=src[own]
  good=actual&~foreign
  patch[good,:3]=rawrgb[good];patch[good,3]=255
  # Hidden support is built from a normalized smooth interior of the same
  # donor, never nearest-pixel extrusion (which produces narrow stripes).
  # Use actual source colors only for ownership; use actual donor paint for
  # hidden areas whenever available and clean.
  join=own
  if k=='hair_far' and p in ('opening','cheek'):
   join=own|(owner==ids['hair_back'])
  if k in ('hair_back','hair_side') and p not in ('opening','cheek'):
   join=own|(owner==ids['hair'])
  need=foreign | (higher&~good&morph(join,36 if k in ('hair_back','hair_far','hair_side') else 22))
  if k=='legs' and p not in ('opening','cheek'):
   need&=(da>45)|belt
  if k in ('wing_l','wing_r','arm_left','arm_right'):
   # A feather/sleeve donor has an actual continuous shape. Extrapolation
   # beyond its own alpha would draw a white or blue false tip inside hair.
   # The only synthesized hidden pixels allowed here replace foreign ink
   # INSIDE a genuine donor silhouette.
   need=foreign & (da>104) & morph(own,20)
  # Hair's pale interior may be behind a sleeve at rest even if its visible
  # donor geometry opens there while the lock rotates; fill only below that
  # genuine foreground, from same-material donor.
  seeds=(own|good)&(patch[...,:3].max(2)>112)&(patch[...,3]>150)
  if np.any(need):
   ys,xs=np.where(need|seeds);x0,x1=max(0,xs.min()-12),min(W,xs.max()+13);y0,y1=max(0,ys.min()-12),min(H,ys.max()+13)
   sub=patch[y0:y1,x0:x1];sd=seeds[y0:y1,x0:x1];nd=need[y0:y1,x0:x1]
   col=sub[...,:3].astype(np.float32)/255
   remaining=nd.copy()
   for rad in (4.,9.,17.,30.,48.):
    weight=blur(sd,rad);valid=remaining&(weight>.065)
    if not valid.any():continue
    for ch in range(3):
     c=blur(col[...,ch]*sd,rad)/np.maximum(weight,.002)
     sub[...,ch][valid]=np.uint8(np.clip(c[valid],0,1)*255)
    sub[...,3][valid]=255;remaining[valid]=False
  parts[k]=patch
  print(' ',k,'visible',int(own.sum()),'underlap',int((patch[...,3]>0).sum()-own.sum()),'discarded hidden ink',int(foreign.sum()),flush=True)
 comp=Image.new('RGBA',(W,H))
 for k in order:comp.alpha_composite(Image.fromarray(parts[k]))
 assert np.array_equal(np.asarray(comp),src),('neutral mismatch',p)
 return parts,comp

def surface(p,src,owner,order):
 # Same Angelessa form volume as the existing material, but the feather
 # differential is evaluated only on actual wing owners. No feather
 # envelope derivative is baked into neighboring sleeves/hair.
 centers={'provided':((307,213),(323,426),(135,375),(530,398)),
 'crossed':((312,233),(329,408),(142,415),(536,421)),
 'thinking':((333,233),(356,454),(154,429),(548,411)),
 'hair_touch':((326,244),(340,443),(154,430),(563,415)),
 'opening':((321,156),(317,324),(144,310),(479,307)),
 'cheek':((312,187),(324,350),(152,307),(475,289))}
 face,ribs,wl,wr=centers[p];s=p in ('opening','cheek')
 H,W=src.shape[:2];y,x=np.ogrid[:H,:W];x=x.astype(np.float32)/2;y=y.astype(np.float32)/2
 def g(c,rx,ry,d,l=0):
  return d*np.exp(-.5*((x-c[0]-l*(y-c[1]))/rx)**2-.5*((y-c[1])/ry)**2)
 body=g(face,53 if s else 79,58 if s else 77,29 if s else 36,-.10)
 body+=g((face[0]-21,face[1]+20),44,34,8,-.18)+g((face[0]-12,face[1]+6),15,21,4)
 body+=g(ribs,83 if s else 114,100 if s else 151,51 if s else 63,.05)
 body+=g((ribs[0]-71,ribs[1]-28),43,58,14)+g((ribs[0]+74,ribs[1]-26),44,61,13)
 body+=g((ribs[0]+12,550 if s else 883),112,203 if s else 285,50 if s else 71,.07)
 body+=g((326 if p=='opening' else 370,520 if p=='opening' else 582),75,85,31,-.24) if s else g((164,1105),37,215,22,.018)
 dy,dx=np.gradient(body*2.0);rgba=src.astype(np.float32)/255;r,gr,b,a=rgba.transpose(2,0,1)
 l=.26*r+.63*gr+.11*b
 for k,mid,sign in [('wing_l',wl,-1),('wing_r',wr,1)]:
  mask=owner==order.index(k)+1
  # Unmasked feather curvature is smooth across the edge; blending its
  # derivative only on the owning material removes the false bevel.
  feather=g(mid,61 if s else 75,164 if s else 233,45,sign*.18)+g((mid[0]-sign*24,mid[1]+123),37,124,11,sign*.095)
  fy,fx=np.gradient(feather*2.0)
  dy[mask]=fy[mask];dx[mask]=fx[mask]
 # Keep broad author-painted shading in each material without deriving a
 # relief ridge from neighboring outlines or alpha transitions.
 groups=[['torso','lap','legs','arm_left','arm_right','foot'],['head','mouth','neckline'],['hair','hair_back','hair_far','hair_side'],['wing_l','wing_r']]
 for keys in groups:
  ids=[order.index(k)+1 for k in keys if k in order]
  mask=np.isin(owner,ids);support=mask*a*smooth(.16,.54,l)
  low=blur(l*support,13)/np.maximum(.15,blur(support,13))
  wide=blur(l*support,42)/np.maximum(.15,blur(support,42))
  interior=smooth(.82,.99,blur(mask,14))
  detail=(low-wide)*interior*5.2
  gy,gx=np.gradient(detail*2);dy[mask]+=gy[mask];dx[mask]+=gx[mask]
 grad=np.stack((-dx,-dy),2);extent=np.linalg.norm(grad,axis=2)
 grad*=np.minimum(1,.59/np.maximum(extent,.001))[...,None]
 n=np.dstack((grad,np.ones((H,W),np.float32)));n/=np.linalg.norm(n,axis=2)[...,None]
 return Image.fromarray(np.uint8(np.rint((n*.5+.5)*255)))

def emit(p,src,parts,comp,owner,order,ref,blocks,stage):
 out=stage/p;out.mkdir(parents=True,exist_ok=True)
 if p in ('opening','cheek'):
  # A separate depth slot, not a separately animated bone. Same root pivot
  # as hair_back; parent-child relative transform is identity.
  b=blocks.get('hair_far',blocks['hair_back']);b=b.replace('id="hair_back"','id="hair_far"').replace('key = "hair_back"','key = "hair_far"').replace('parent = "torso"','parent = "hair_back"')
  b=b.replace('texture_path = "res://assets/textures/characters/angelessa/authored_v3/'+p+'/hair_back.png"','texture_path = "res://assets/characters/angelessa_pilot/'+p+'/hair_far.res"').replace('/hair_back.res','/hair_far.res')
  if p=='opening':
   # Curl tip physically rests against the folded sleeve. Its upper long
   # lock is still animated from the original torso/head-pinned root.
   b=re.sub(r'^parent = .*$', 'parent = "torso"', b, flags=re.M)
   blocks['hair_back']=re.sub(r'^parent = .*$', 'parent = "arm_left"', blocks['hair_back'], flags=re.M)
  blocks['hair_far']=b
 if p=='provided':
  # Left layer shares the exact front-hair transform, occupying a separate
  # draw slot behind the sleeve. Remaining rear hair retains its old sway.
  b=blocks.get('hair_side',blocks['hair_back']).replace('id="hair_back"','id="hair_side"').replace('key = "hair_back"','key = "hair_side"').replace('parent = "head"','parent = "hair"')
  hp=re.search(r'^pivot = Vector2\([^)]*\)',blocks['hair'],re.M)[0]
  b=re.sub(r'^pivot = Vector2\([^)]*\)',hp,b,flags=re.M)
  b=re.sub(r'^texture_path = .*$',f'texture_path = "res://assets/characters/angelessa_pilot/{p}/hair_side.res"',b,flags=re.M)
  blocks['hair_side']=b
 rec={}
 for i,k in enumerate(order):
  im=Image.fromarray(parts[k]);x0,y0,x1,y1=im.getchannel('A').getbbox()
  x0=max(0,(x0//2)*2-8);y0=max(0,(y0//2)*2-8);x1=min(im.width,(x1+1)//2*2+8);y1=min(im.height,(y1+1)//2*2+8)
  im.crop((x0,y0,x1,y1)).save(out/(k+'.png'),optimize=True)
  b=blocks[k]
  for field,val in {'content_offset':f'Vector2({x0//2}, {y0//2})','content_size':f'Vector2({(x1-x0)//2}, {(y1-y0)//2})','z_index':str(i),
   'packed_texture_path':f'"res://assets/characters/angelessa_pilot/{p}/{k}.res"'}.items():
   b=re.sub(r'^'+field+r' = .*$',field+' = '+val,b,flags=re.M)
  blocks[k]=b
  rec[k]={'offset':[x0//2,y0//2],'size':[(x1-x0)//2,(y1-y0)//2],'visible':int((owner==i+1).sum())}
 orig=ref.read_text();head=orig.split('[sub_resource')[0];tail=orig[orig.rfind('[resource]'):]
 if 'hair_far' in blocks and 'SubResource("hair_far")' not in tail:tail=tail.replace('SubResource("hair_back")','SubResource("hair_back"), SubResource("hair_far")')
 if 'hair_side' in blocks and 'SubResource("hair_side")' not in tail:tail=tail.replace('SubResource("hair_back")','SubResource("hair_back"), SubResource("hair_side")')
 # reference full source for stack/depth support, not old composited PNG.
 tail=re.sub(r'^reference_texture = .*$',f'reference_texture = "res://assets/characters/angelessa_pilot/{p}/reference.res"',tail,flags=re.M)
 (out/ref.name).write_text(head+''.join(blocks[k] for k in order)+tail)
 surface(p,src,owner,order).save(out/'form.png',optimize=True)
 comp.save(out/'reference.png',optimize=True)
 Image.fromarray(owner).save(out/'owner-map.png')
 (out/'registration.json').write_text(json.dumps({'order':order,'layers':rec},indent=2))
 print('DONE',p,flush=True)
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--stage',type=Path,required=True);ap.add_argument('--pose',choices=POSES,action='append');a=ap.parse_args()
 for p in (a.pose or POSES):
  src,donor,direct,ref,blocks=(seated(p) if p in ('opening','cheek') else standing(p))
  order=ORDERS[p];owner=score_owner(p,src,donor,direct,order)
  if p in ('opening','cheek'):
   full=donor['hair_far'].copy();mask=donor['hair_back'][...,3]>0;full[mask]=donor['hair_back'][mask];donor['hair_far']=full
  parts,comp=parts_from(p,src,donor,order,owner)
  emit(p,src,parts,comp,owner,order,ref,blocks,a.stage)
if __name__=='__main__':main()
