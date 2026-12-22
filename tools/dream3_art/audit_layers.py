"""Check actual neutral source-over reconstruction, using a dark and a light matte."""
from pathlib import Path
import numpy as np
from PIL import Image
root=Path(__file__).resolve().parents[2]/'assets/dream3/shadow_cast'
worst_rgb=0.
max_alpha_area=0.
sets=0
for rig in sorted(root.glob('*/*.rig.tres')):
 d=rig.parent
 ref=Image.open(d/'drawing.png').convert('RGBA');pose=Image.new('RGBA',ref.size)
 for name in ['legs','torso','head','arm_right']:
  layer=Image.open(d/(name+'.png')).convert('RGBA');assert layer.size==ref.size
  assert layer.getchannel('A').getbbox() is not None,(d,name)
  pose=Image.alpha_composite(pose,layer)
 rr=np.asarray(ref).astype('int16');aa=np.asarray(pose).astype('int16')
 active=rr[:,:,3]>8
 for base in [24,222]:
  # Difference in displayed RGB of the two straight-alpha images.
  def rgb(a): return a[:,:,:3]*(a[:,:,3:4]/255.)+base*(1-a[:,:,3:4]/255.)
  diff=abs(rgb(aa)-rgb(rr)).mean(axis=2)
  worst_rgb=max(worst_rgb,float(diff[active].mean()))
 badfrac=float((abs(rr[:,:,3]-aa[:,:,3])[active]>12).mean())
 max_alpha_area=max(max_alpha_area,badfrac)
 assert badfrac<.01,(d,badfrac)
 sets+=1
print(f'{sets} artwork/rig sets; worst mean matte channel difference {worst_rgb:.4f}/255; largest >12 alpha deviation {max_alpha_area*100:.3f}% of inked pixels')
