"""Local paper/cloth relief fields. Masks are inside the artist's ink, never an outline.
Used by the same Liza finish for single-colour plates; keeps source albedo unmodified."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageFilter
def blur(a,r):
 return np.asarray(Image.fromarray(np.uint8(np.clip(a,0,1)*255)).filter(ImageFilter.GaussianBlur(max(.01,r)))).astype(np.float32)/255
def edge_distance(mask):
 # approximate Euclidean interior distance with diagonal and axial neighbours.
 h,w=mask.shape;pos=np.arange(w,dtype=np.float32);D=np.where(mask,4096.,0.).astype('float32');diag=1.4142
 for y in range(1,h):
  prev=D[y-1];v=np.minimum(D[y],prev+1.);v[1:]=np.minimum(v[1:],prev[:-1]+diag)
  v[:-1]=np.minimum(v[:-1],prev[1:]+diag)
  D[y]=np.minimum.accumulate(v-pos)+pos
 for y in range(h-2,-1,-1):
  prev=D[y+1];v=np.minimum(D[y],prev+1.);v[1:]=np.minimum(v[1:],prev[:-1]+diag)
  v[:-1]=np.minimum(v[:-1],prev[1:]+diag)
  D[y]=(np.minimum.accumulate((v+pos)[::-1])[::-1]-pos)
 return np.maximum(0,D)
root=Path(__file__).resolve().parents[2]/'assets/dream3/shadow_cast'
for p in root.glob('*/drawing.png'):
 im=np.asarray(Image.open(p).convert('RGBA')).astype(np.float32)/255.
 R,G,B,A=im.transpose(2,0,1);h,w=A.shape
 y,x=np.mgrid[:h,:w];y=y/h;x=x/w
 # Preserve black skin and white eyes, including small fingers touching hair/garments.
 chroma=im[:,:,:3].max(2)-im[:,:,:3].min(2);val=.27*R+.58*G+.15*B
 drawable=(A>.42)&(val>.095);hair=(R>G*1.13)&(R>B*1.09)&(val>.11)&(y<.345)
 if p.parent.name=='hero_lying':hair=(R>G*1.13)&(R>B*1.09)&(val>.11)&(x>.68)
 # Garment masses separated by colour as well as linework, so the pale sleeves, navy
 # overalls and the strands around a black cheek do not become one flat cylinder.
 masks=[hair,(~hair)&(R>B*1.125), (~hair)&(B>R*1.07), (~hair)&(G>R*1.065),np.ones_like(hair)]
 left=drawable.copy();depth=np.zeros((h,w),np.float32);cavity=np.zeros_like(depth);hairshine=np.zeros_like(depth)
 for i,ms in enumerate(masks):
  zone=left&ms;left&=~zone
  if not zone.any():continue
  d=edge_distance(zone);rad=max(4,h*(.034 if i==0 else .048))
  # Smooth bevel within pigment, with a flat top rather than a round CG outline.
  m=np.minimum(d/rad,1.);sc=np.sqrt(np.maximum(0.,1.-(1.-m)**2))
  z=blur(sc,h*.004)
  depth+=z*zone
  cavity+=zone*(1.-z)**1.18
  if i==0:
   # A broad painterly highlight follows the shape of each hair mass, not white rim.
   hairshine=zone*np.sin(np.pi*np.clip(z*.85,0,1))**2
 dy,dx=np.gradient(blur(depth,h*.007))
 slope=np.clip((-.70*dx-.34*dy)*h*.034,-1.,1.)
 # RGB: signed paper slope, local underpainting, soft hair luster.
 field=np.stack([.5+.5*slope,np.clip(cavity,0,1),hairshine],2)
 Image.fromarray(np.uint8(field*255)).save(p.parent/'paper_field.png')
