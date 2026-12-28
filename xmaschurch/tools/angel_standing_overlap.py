import numpy as np
from PIL import Image,ImageFilter

def morph(mask,px,dilate=True):
    m=Image.fromarray(np.uint8(mask)*255)
    f=ImageFilter.MaxFilter if dilate else ImageFilter.MinFilter
    # separable rolling windows, radius px
    a=np.asarray(m)>128; out=a.copy()
    if dilate:
      steps=[]; n=px
      while n>0:
        t=min(n, 2**len(steps));steps.append(t);n-=t
      for axis in (0,1):
        for step in steps: out |= np.roll(out,step,axis)|np.roll(out,-step,axis)
      return out
    return ~morph(~a,px,True)

def aligned_wing(donor,target,right,y0,sy):
    # Fit outer contour of the actual neutral target, never internal cut line.
    a=np.asarray(donor)[...,3]>128;b=np.asarray(target)[...,3]>128
    ys=np.where(a.any(1))[0]; dy0=ys.min()
    points=[]
    for y in range(int(y0+30),min(b.shape[0],int(y0+sy*(ys.max()-dy0)-22)),12):
      yy=int(dy0+(y-y0)/sy)
      if yy<0 or yy>=a.shape[0] or not a[yy].any() or b[y].sum()<20: continue
      xd=np.where(a[yy])[0];xt=np.where(b[y])[0];p=(xd.max() if right else xd.min());q=(xt.max() if right else xt.min());points.append([p,yy-dy0,q])
    j=np.asarray(points,float);x=j[:,:2];x=np.c_[x,np.ones(len(x))];q=j[:,2]
    # Regularize scale and shear to avoid weakly constrained lower cut geometry
    X=np.vstack([x,[120,0,0],[0,180,0]]);Y=np.r_[q,120.,0.]
    z=np.linalg.lstsq(X,Y,rcond=None)[0];sx,sh,tx=z; sx=np.clip(sx,.72,1.3);sh=np.clip(sh,-.23,.23);tx=np.median(q-sx*j[:,0]-sh*j[:,1]);
    A=np.array([[sx,sh,tx-sh*dy0],[0,sy,y0-sy*dy0],[0,0,1.]])
    print('fit',right, 'scale',sx,sy,'shear',sh,'err',np.median(abs(x@np.array([sx,sh,tx])-q)),flush=True)
    return donor.transform(donor.size,Image.Transform.AFFINE,tuple(np.linalg.inv(A).ravel()[:6]),Image.Resampling.BICUBIC)

def fix(pose,order,parts,comp,owner,complete):
    if pose=='provided':return order,parts,comp,owner
    orig=np.asarray(comp).copy(); baseline=owner.copy(); parts=parts.copy();
    for k in ('wing_l','wing_r'):
      if k=='wing_l' and pose=='crossed':continue
      idx=order.index(k)+1; part=np.asarray(parts[k]).copy();a=part[...,3].copy(); normal=a>127; solid=a>245
      if k=='wing_l':
        y0=468 if pose=='thinking' else 468 # same authored outer arch in other poses; tiny free fragments are not top
        sy=1.0; donor=complete['crossed'][k]
      else:
        y0=456 if pose=='crossed' else 470;sy=1.30 if pose=='crossed' else 1.31;donor=complete['provided'][k]
      donor=np.asarray(aligned_wing(donor,parts[k],k=='wing_r',y0,sy)).copy()
      # Target interior cut adjacency: only actual higher foreground, and
      # sufficiently close to existing slice to cover relative idle movement.
      high=baseline>idx; higher=Image.new("RGBA",comp.size)
      for key in order[idx:]:higher.alpha_composite(parts[key])
      opaque=np.asarray(higher)[...,3]==255
      near_high=morph(high,15); near_wing=morph(normal,88)
      support=high&opaque&near_wing&(donor[...,3]>190)
      # old hand-cut foreground strokes on a wing are at internal boundaries,
      # not the outside silhouette: replace only narrow edge zone against
      # higher foreground, taking feather pigment from the actual full donor.
      # Compute outer feather edge by row, and leave the artist's outer ink.
      H,W=a.shape; xx=np.arange(W)[None,:]; outer=np.zeros(H,np.int32)
      for y in range(H):
        ids=np.where(normal[y])[0];outer[y]=(ids.max() if k=='wing_r' else ids.min()) if ids.size else (-999 if k=='wing_r' else 9999)
      far_outer=(outer[:,None]-xx>13) if k=='wing_r' else (xx-outer[:,None]>13)
      fringe=normal&~morph(normal,15,False)&near_high&far_outer&(donor[...,3]>220)
      # Keep clean cool-colored feather details on the outer paint; replace
      # old slice's striping only if dark or contaminated by warm pigment.
      rgb=part[...,:3].astype(np.int16); drgb=donor[...,:3].astype(np.int16);
      warm=rgb[...,0]>rgb[...,2]+8; dark=rgb.mean(2)<106
      hidden_fringe=fringe & high & opaque
      visible_fringe=fringe & ~high & (warm|dark) & (drgb[...,2]>=drgb[...,0]-6) & (drgb.mean(2)>rgb.mean(2)+22)
      edit=(support|hidden_fringe|visible_fringe)
      part[edit]=donor[edit]
      # Do not expand any authored outside silhouette: support is hidden,
      # visible correction retains existing coverage exactly.
      part[visible_fringe,3]=a[visible_fringe]
      parts[k]=Image.fromarray(part)
      print(pose,k,'hidden',np.count_nonzero(support),'fringe vis',np.count_nonzero(visible_fringe),flush=True)
    import build_angel_supplied as base
    img,new_owner=base.layer_stack(order,parts)
    assert np.array_equal(np.asarray(img)[...,3],orig[...,3]),pose
    print(pose,'neutral changed',np.sum(np.any(np.asarray(img)!=orig,axis=2)),flush=True)
    return order,parts,img,new_owner
