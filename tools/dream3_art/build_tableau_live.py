#!/usr/bin/env python3
"""Separate already-visible secondary limbs and head details from original cels.
Original pigment is authoritative; no generated body parts or new paint."""
from pathlib import Path
import json,re,subprocess,sys,hashlib
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
import build_family_live as F
OUT=F.ART/"tableau_live"
FIELDS="res://assets/dream3/tableau_live/tableau_fields.res"
# Secondary sleeves: source-frame polygon and visible shoulder in tenths of UV.
ARM={
"boy_ground":("6,4 7,4.2 8.2,6.6 9.1,8.5 7.7,8.6 6.7,6.5 5.9,5.3",(6.6,4.15)),
"father_seat":("3.2,2.1 2.4,2.3 1.6,3.8 1.5,4.9 3,5.2 4.5,5 3.8,4.5 3.2,4.1 3.5,3.4",(3.2,2.4)),
"liza_seat":("5,2.1 4.3,2.4 4.1,4.3 3.2,4.7 3.5,5 5.25,4.7 5.4,3.4",(4.7,2.5)),
"swing_boy":("4,3.4 3.3,3.1 1.9,3.7 .7,3 0,3.2 0,4.4 1.5,5.45 3.3,5.1 3.8,4.4",(3.6,3.65)),
"father_push":("5.75,1.9 6.8,1.6 6.9,3 7.75,4.7 9,5.4 10,5.5 10,5.9 8.7,5.8 7.2,5.1 6.2,3.7",(6.3,2.1)),
"young_tea":("4,2 2.8,2 1.6,2.75 1.2,4.5 2.1,5.65 4.5,5.7 5.35,5.55 5.05,4.8 3.5,4.6 3.6,3.4",(3.1,2.45)),
"liza_camera":("3.3,1.4 2.15,1 1.5,1.2 1.4,3.1 2.6,3.3 3.4,2.1",(3.1,2.3)),
"son_down":("7.2,1.2 8.2,1.5 9.5,3.8 9.2,5.2 8.3,6.75 7.3,8.55 5.9,8.4 6.7,6.25 7.75,4.4 7.65,3",(7.7,1.7)),
"son_up":("2.3,2.5 3.2,2.8 3.3,4 2.4,5.5 2.05,7.8 1.1,9.3 .2,9.05 1.05,6.2 .85,4",(2.2,3.15)),
"friend_cap":("2.6,2.05 1.4,2.6 .2,3.8 .2,4.9 1.7,5.3 2.7,4.9 1.4,4.4 1.55,3.8 2.6,3.3",(2.25,2.6)),
"hero_seat":("4.9,1.3 3.55,1.2 2.4,2.2 1.2,3.7 1.6,4.6 3.9,5.3 4.15,6.6 5.25,6.3 4.9,4.8 3.3,3.8 4.5,2.4",(3.4,2.15)),
"hero_lying":("6.35,2.2 7.1,1.7 8.3,3.55 9.2,3.75 9.7,5 9.1,5.55 8,5.6 6.8,4.1",(6.8,2.5)),
"hero_listen":("4.3,1.4 3.2,1.5 1.8,2.05 1,3.7 .5,4.65 2.3,5.35 4.6,6.9 5.25,6.65 4.2,4.8 3,4.4 3.5,3.2",(3.2,1.75)),
"girl_glass_reach":("3.4,2.3 2.4,3 1.5,3.6 1.6,4.4 1.15,5.7 1.7,6.1 2.45,5.9 2.45,4.45 3.1,3.9",(2.9,2.75)),
"girl_vision_down":("3.4,2.2 2.45,2.65 1.15,3.6 1.6,4 1.2,5.55 1.5,6.25 2.4,6 2.65,3.7 3.15,3.35",(2.75,2.6)),
"father_carry":("7.1,2 8.6,2.4 9.5,3.5 9.5,4.2 7.7,4.45 5.3,3.9 5.2,3.45 7.5,3.6 7,2.8",(7.75,2.35)),
"father_floor":("6.1,2.3 6.9,2.6 7,3.7 8.5,4.2 9.8,4.35 9.8,5.15 8.3,5.4 6.5,4.65",(6.7,2.7)),
"friend_curls":("4.1,1.2 2.6,1.2 1,2.5 .1,3.5 1.1,4 2.5,3.9 3.1,3.1 2.65,2.7 3.85,2.4",(3.4,1.65)),
"mother":("4.5,1.85 3.1,1.9 1.45,2.65 1.15,3.45 1.75,3.9 4.2,3.8 5.6,3.45 5.55,3.15 3.9,3.3 2.85,3.2 3.6,2.5",(3.05,2.0)),
"girl_star":("5.35,2.45 6.7,2.7 8.15,3 9.35,2.8 10,3.1 10,4 8.8,3.85 6.8,3.5 5.4,3.5",(5.55,2.7)),
# second figure remains attached to father's support; do not move independently.
"holiday_hold":("2.0,1.9 3.0,1.7 3.8,2.1 4.6,3.4 5.9,3.55 5.7,4 3.2,4.2 1.5,3.8 1.2,2.5",(2.4,2.1)),
}
F.OUT=OUT;F.FIELDS=FIELDS
source=(F.ROOT/"scenes/dreams/snow_road/cast_finish.gd").read_text().split("const EYES := {")[1].split("const CHILD")[0]
EYES={m[0]:tuple(float(x) for x in m[1].split(",")) for m in re.findall(r'"([^"]+)":\s*Vector4\(([^)]+)\)',source)}
def register_young_tea_outline(labels, visible):
  """The sleeves own their original exterior contour, not an inset patch.

  The old helpers have a thin torso-owned ring around both sleeve cutouts.
  A live wrist rotates away from that ring, leaving a second lit line.
  Reassign only existing author pixels between each shoulder/elbow cut
  and its outer contour; do not extend alpha beyond the original drawing.
  """
  h,w=visible.shape
  moved=np.zeros_like(visible)
  external=np.zeros_like(visible)
  columns=np.arange(w)
  for y in range(round(h*.191),round(h*.516)):
    for arm,sign in ((3,-1),(2,1)):
      assigned=np.flatnonzero((labels[y]==arm)&visible[y])
      if not assigned.size:continue
      rim=int(assigned[-1] if sign>0 else assigned[0])
      outside=(columns-rim)*sign
      # Don't pull in the lap, collar or the glove on the opposite side.
      side = (columns>w*.67) if sign>0 else (columns<w*.31)
      patch=(outside>=0)&(outside<w*.108)&side&visible[y]&(labels[y]==1)
      labels[y,patch]=arm
      moved[y]|=patch
      # Keep the inner tabs, but remove a stationary undercoat copy of the
      # newly moving anti-aliased sleeve border.
      external[y]|=(outside>=-w*.021)&(outside<w*.108)&side
  return moved,external

def run(k,preview,detached=False):
  src=F.ART/"characters"/k
  if not src.exists():src=F.ART/"shadow_cast"/k
  old=src/(k+".rig.tres");txt=old.read_text()
  ref=Image.open(src/"drawing.png").convert("RGBA");a=np.array(ref);h,w=a.shape[:2];fg=a[...,3]>0
  raw={j:np.array(Image.open(src/(j+".png")).convert("RGBA")) for j in ("legs","torso","head","arm_right")}
  alpha=np.stack([r[...,3] for r in raw.values()])
  score=np.stack([np.abs(r[...,:3].astype(np.int16)-a[...,:3].astype(np.int16)).mean(axis=-1) for r in raw.values()])+(1.-alpha/255.)*28
  score[alpha==0]=10000;own=score.argmin(axis=0).astype(np.int8)
  missing=(alpha.max(axis=0)==0)&fg
  for rad in (2,5,12,25):
    for i in range(4):
      q=missing&(np.asarray(Image.fromarray((alpha[i]>0).astype(np.uint8)*255).filter(ImageFilter.MaxFilter(2*rad+1)))>0)
      own[q]=i;missing[q]=False
  own[missing]=1
  keys=["legs","torso","arm_right","arm_left","head","eyes","hair"];labels=np.array([0,1,4,2])[own]
  pivots={m[0]:tuple(float(x) for x in m[1].split(",")) for m in re.findall(r'key = "([^"]+)"\s+parent = "[^"]*"\s+pivot = Vector2\(([^)]+)\)',txt)}
  feet=tuple(float(x) for x in re.search(r'^feet_pivot = Vector2\(([^)]+)\)',txt,re.M)[1].split(","));pivots["legs"]=feet
  polygon,p=ARM[k];im=Image.new("L",ref.size);ImageDraw.Draw(im).polygon([(float(x)*w/10,float(y)*h/10) for x,y in (q.split(",") for q in polygon.split())],fill=255)
  labels[(np.asarray(im)>0)&(labels<2)&fg]=3;pivots["arm_left"]=(p[0]*w/10,p[1]*h/10)
  yy,xx=np.mgrid[:h,:w];lum=a[...,:3].max(axis=2);sat=a[...,:3].max(axis=2).astype(int)-a[...,:3].min(axis=2)
  e=EYES[k];window=np.zeros((h,w),dtype=bool)
  for ex,ey in [e[:2],e[2:]]:window|=((xx/w-ex)/.075)**2+((yy/h-ey)/.045)**2<1.
  eye=(labels==4)&window&(a[...,:3].min(axis=2)>90);labels[eye]=5
  hair=(labels==4)&(sat>10)&(lum>25)&(yy/h<max(e[1],e[3])+.07)
  if k in ("father_seat","father_push"):hair|=(labels==4)&(yy/h<min(e[1],e[3])-.040)
  hair=(np.asarray(Image.fromarray(hair.astype(np.uint8)*255).filter(ImageFilter.MaxFilter(3)))>0)&(labels==4);labels[hair]=6
  # The head's native pigment is never synthesized; if a pose hides all
  # of an eye or hair, it has no independent moving art for that detail.
  pivots["eyes"]=(w*(e[0]+e[2])*.5,h*(e[1]+e[3])*.5);pivots["hair"]=pivots["head"]
  # The most delicate pose gets one leg/torso/shoulder ownership boundary,
  # including its own exterior antichecker contour.
  contour,external=register_young_tea_outline(labels,fg) if k=="young_tea" else (None,None)
  # Feed registered ownership as visible-only stencils into the same
  # underpaint-aware pipeline as the supplied family layer rigs.
  ordered=np.zeros((7,h,w,4),dtype=np.uint8)
  for i,key in enumerate(keys):
    visible=(labels==i)&fg;ordered[i][visible]=a[visible]
  # Can use existing real hidden stencils, but do not infer missing ones.
  for i,key in enumerate(keys):
    if key not in raw or key=="head":continue
    hidden=(labels>i)&(a[...,3]==255)&(raw[key][...,3]>96)
    if external is not None and key in ("legs","torso"):hidden&=~external
    ordered[i][hidden]=raw[key][hidden]
  if any(np.sum((labels==i)&fg)<11 for i in range(7)):
    print(k,"small parts",[(key,int(np.sum((labels==i)&fg))) for i,key in enumerate(keys)],flush=True)
  # Exact owner assignments are the hand-reviewed semantic split, not a
  # new rematch (same-colored sleeves cannot steal the opposite shoulder).
  source_fg=a[...,3]>128;stencils_fg=alpha.max(axis=0)>128
  iou=float(np.sum(source_fg&stencils_fg)/np.sum(source_fg|stencils_fg))
  saved=F.match_owners;F.match_owners=lambda _a,_raw:(labels,iou)
  dest=(preview/"author_slices"/k if detached else OUT/k)/"sliced"
  dest.mkdir(parents=True,exist_ok=True)
  try:qa=F.make_images(ref,ordered,keys,dest,preview/k)
  finally:F.match_owners=saved
  rig=None
  if not detached:
    rig=F.write_resources(k,keys,pivots,ref,old)
    profile=OUT/k/"live.tres"
    t=profile.read_text()
    for prop,val in {"relief":1.44,"rim":1.44,"highlights":1.44,"line":.90,"breathing":.78,"inertia":.32}.items():
      t=re.sub(r"^"+prop+r" = .*$",f"{prop} = {val}",t,flags=re.M)
    profile.write_text(re.sub(r"^gaze_layer = .*\n","",t,flags=re.M))
  if contour is not None:
    qa["sleeve_contour_reassigned"]={arm:int((contour&(labels==i)).sum()) for arm,i in (("arm_left",3),("arm_right",2))}
  qa["source"]=F.res(src/"drawing.png")
  qa["source_sha256"]={j:hashlib.sha256((src/(j+".png")).read_bytes()).hexdigest() for j in ("drawing","legs","torso","head","arm_right")}
  print(k,qa,flush=True)
  return rig,qa
def main():
  import argparse
  parser=argparse.ArgumentParser(description=__doc__)
  parser.add_argument("preview",type=Path)
  parser.add_argument("--detached-young-tea",action="store_true",help="Render corrected registered cels without touching the project or field atlases")
  args=parser.parse_args()
  preview=args.preview;preview.mkdir(parents=True,exist_ok=True)
  if args.detached_young_tea:
    _,qa=run("young_tea",preview,detached=True)
    (preview/"registration.json").write_text(json.dumps(qa,indent=2)+"\n")
    return
  rigs=[];records={}
  for k in ARM:
    rig,records[k]=run(k,preview);rigs.append(rig)
  (OUT/"registration.json").write_text(json.dumps(records,indent=2)+"\n")
  pack=[sys.executable,str(F.PACK),"--lossless-close","--out",str(OUT/"packed"),"--fields-out",FIELDS]
  for rig in rigs:pack+=["--rig",str(rig)]
  subprocess.run(pack,cwd=F.ROOT,check=True)

if __name__=="__main__":
  main()
