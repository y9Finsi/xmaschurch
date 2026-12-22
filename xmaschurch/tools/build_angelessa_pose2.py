#!/usr/bin/env python3
"""Register the approved standalone Pose II assets to the shared seated atlas.

Usage: python3 tools/build_angelessa_pose2.py /path/to/Angelessa-Pose-II/assets
Implementation intentionally keeps the PNG-derived anatomy intact. No image
from the stand, including its preview scene or 2D stage lighting, is imported.
"""
from pathlib import Path
from sys import argv
from PIL import Image, ImageFilter
import numpy as np

src=Path(argv[1])
dst=Path(__file__).resolve().parent.parent/"assets/textures/characters/angelessa/pose2"
dst.mkdir(parents=True,exist_ok=True)
# First-person composition/seat anchor. Maps (u,v) of the approved 753x1488 atlas
# to (66+.695*u, 2+.690*v) in the fixed v4 opening / closing quad.
t=(1/.695,0,-66/.695,0,1/.690,-2/.690)
def remap(name,mode="RGBA"):
    im=Image.open(src/(name+".png")).convert(mode)
    assert im.size==(753,1488), im.size
    return im.transform((592,1032),Image.Transform.AFFINE,t,Image.Resampling.BICUBIC)

for name in ("core","wing_l","wing_r"):
    remap(name).save(dst/(name+".png"),optimize=True)

def write(name,img):
    Image.fromarray(np.uint8(np.rint(np.clip(img,0,1)*255))).save(dst/(name+".png"),optimize=True)

# Transform each channel separately to avoid tying the tangent/feather data
# to the skin mask through RGBA premultiplied filtering.
data=Image.open(src/"studio_surface.png")
channels=[np.asarray(ch.transform((592,1032),Image.Transform.AFFINE,t,Image.Resampling.BICUBIC,
                                  fillcolor=(128 if i<2 else 0)),dtype=np.float32)/255
          for i,ch in enumerate(data.split())]
normal=np.stack((channels[0]*2-1,channels[1]*2-1,np.ones((1032,592))),axis=-1)
normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
write("relief_n",normal*.5+.5)

body=np.asarray(remap("core"),dtype=np.float32)/255
def ramp(a,b,x):
    x=np.clip((x-a)/(b-a),0,1)
    return x*x*(3-2*x)
cloth=ramp(-.085,.035,body[...,2]-body[...,0])*ramp(.20,.47,body[...,2])*body[...,3]
cloth=np.asarray(Image.fromarray(np.uint8(cloth*255)).filter(ImageFilter.GaussianBlur(3)),dtype=np.float32)/255
write("surface_masks",np.stack((channels[3],channels[2],cloth),axis=-1))
