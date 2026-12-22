#!/usr/bin/env python3
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps
import csv, re, sys
from statistics import median

base = Path(sys.argv[1])
before, after = base/'evidence'/'before', base/'evidence'/'after'
out = base/'evidence'
def box(name, variant):
    p=(before if variant=='B11' else after)/(name+'.png')
    return ImageOps.fit(Image.open(p).convert('RGB'),(478,269),method=Image.Resampling.LANCZOS)
def table(title, filename, names):
    sheet=Image.new('RGB',(984,62+len(names)*306),'#16191d')
    draw=ImageDraw.Draw(sheet)
    draw.text((12,10),title,fill='#fff0d8')
    draw.text((12,32),'B11 before',fill='#ebebeb')
    draw.text((498,32),'Night Art candidate after',fill='#ebebeb')
    for i,(name,label) in enumerate(names):
        y=54+i*306
        for x,version in [(12,'B11'),(494,'candidate')]:
            f=(before if version=='B11' else after)/(name+'.png')
            if f.exists():
                sheet.paste(box(name,version),(x,y))
        draw.text((12,y+274),label,fill='#ebebeb')
    sheet.save(out/filename,quality=91,optimize=True)

table('Xmaschurch | courtyard / physical sources','XMAS_NIGHT_ART_OUTDOORS.jpg',[
 ('w0_facade','Gate, day'),
 ('w1_facade','Gate, dusk'),
 ('w2_facade','Gate, night'),
 ('w2_yard_bath','Bath-house lantern, night'),
 ('w1_cemetery_entrance','Cemetery, dusk: context / unchanged'),
])
table('Xmaschurch | room, source and surface A/B','XMAS_NIGHT_ART_ROOMS.jpg',[
 ('w0_west_inside','Day window: west, interior'),
 ('w1_west_outside','Dusk window: west, exterior'),
 ('w2_kitchen','Kitchen, night'),
 ('w1_bedroom_sill','Bedroom at dusk'),
 ('kitchen_cabinet','Kitchen cabinet close-up, unchanged atlas plus micro maps'),
 ('kitchen_floor','Clinker close-up, preserved grout and brick rotation'),
])
table('Xmaschurch | Dream 1 / route lighting A/B','XMAS_NIGHT_ART_DREAM1.jpg',[
 ('d1_kitchen','Dream kitchen: comparison witness / no edit'),
 ('d1_yard','Approaching the garage'),
 ('d1_GarageCameraEnd','Inside the garage: registered painted metal'),
 ('d1_wood','Clearing: comparison witness / no edit'),
 ('d1_angel','Finale: comparison witness / no edit'),
])
def parse(p):
    pat=r'NIGHT_ART_VIEW (\S+) gpu=([\d.]+) draw=(\d+) shadow=(\d+) prim=(\d+) cam=(.+)'
    return {name:(float(gpu),int(draw),int(shadow),int(prim),pos) for name,gpu,draw,shadow,prim,pos in re.findall(pat,p.read_text())}
a,b=({**parse(base/'audit'/f'render_{v}_world.log'),**parse(base/'audit'/f'dream_{v}.log'),**parse(base/'audit'/f'focus_{v}.log')} for v in ['before','after'])
with (out/'tables'/'render_comparison.tsv').open('w',newline='') as f:
    w=csv.writer(f,delimiter='\t')
    w.writerow(['camera','baseline_gpu_ms','baseline_draws','baseline_shadow_draws','baseline_primitives','candidate_gpu_ms','candidate_draws','candidate_shadow_draws','candidate_primitives','same_rounded_pos'])
    for k in sorted(a.keys() & b.keys()):
        w.writerow((k,*a[k][:-1],*b[k][:-1],a[k][-1]==b[k][-1]))
    ds=[b[k][1]-a[k][1] for k in a.keys()&b.keys()]
    print('Matched frames and draw change:',len(ds),min(ds),median(ds),max(ds))
