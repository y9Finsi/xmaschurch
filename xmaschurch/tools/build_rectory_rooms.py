#!/usr/bin/env python3
"""Author the rectory's PSX room meshes in Godot metres; see house_rooms/PROVENANCE.md."""
from collections import defaultdict
from io import BytesIO
from itertools import pairwise
import json, math as m, pathlib as p, random, struct, sys
from PIL import Image, ImageDraw, ImageOps

sources, out = map(p.Path, sys.argv[1:3])
out.mkdir(parents=True, exist_ok=True)
r = random.Random(7354)
sources_by_key = {
    "plaster": "plaster.jpg", "wood": "wood_table_worn.jpg",
    "linen": "rough_linen.jpg", "ceramic": "rounded_square_tiled_wall.jpg",
}
mat = {}
meshes = defaultdict(lambda: defaultdict(list))

def swatch(name, source, color, spread, wet=.87, metal=0, emit=None, marks=None):
    path = sources / sources_by_key[source]
    img = ImageOps.autocontrast(Image.open(path).convert("L")).resize((256, 256), Image.Resampling.LANCZOS)
    mid = sum(img.tobytes()) / (256 * 256)
    img = Image.merge("RGB", [img.point(lambda n: min(255, max(0, round(c + (n - mid) * spread)))) for c in color])
    if marks:
        marks(img)
    buf = BytesIO()
    img.save(buf, format="JPEG", quality=88, subsampling=0, optimize=True)
    mat[name] = buf.getvalue(), wet, metal, emit
    return name

def woven_border(img, rug=False):
    d = ImageDraw.Draw(img)
    if rug:
        for k, width, c in [(4, 4, "#58473a"), (10, 5, "#ad8962"), (18, 2, "#ad8962"), (24, 6, "#452c29")]:
            d.rectangle((k,k,255-k,255-k),outline=c,width=width)
        for x in range(32,231,32):
            for y in range(39,221,44):
                d.polygon([(x-7,y),(x,y-5),(x+7,y),(x,y+5)],fill="#7f5e49")
                d.point((x,y),fill="#c79975")
        for i in range(4400):
            x,y = r.randrange(256),r.randrange(256)
            c=img.getpixel((x,y)); n=r.randint(-24,23)
            d.point((x,y),fill=tuple(min(255,max(0,v+n)) for v in c))
    else:
        for i in (19, 22, 108, 111, 198, 201):
            for y in range(256):
                d.point((i,y), tuple(round(v*.81) for v in img.getpixel((i,y))))

def cloth_pattern(img):
    d = ImageDraw.Draw(img)
    for x in range(256):
        for y in range(256):
            fx,fy=(x+2)%48,(y+2)%61
            val = -15 if fx < 4 else 4 if fx < 7 else 0
            val += -15 if fy < 4 else 4 if fy < 7 else 0
            if 22<=fx<=24 or 30<=fy<=32:
                val += 13
            if val:
                d.point((x,y),tuple(min(255,max(0,v+val)) for v in img.getpixel((x,y))))

lime = swatch("Flaked warm limewash","plaster",(164,160,143),.37,marks=woven_border)
sage = swatch("Old grey olive oil paint","plaster",(100,108,88),.31)
wood = swatch("Smoked scrubbed pine","wood",(114,81,56),.57)
dark = swatch("Rubbing on dark stained pine","wood",(80,58,44),.42)
enamel = swatch("Olive enamel kettle","plaster",(93,114,92),.25,.44,.15)
iron = swatch("Old iron with chips","plaster",(63,59,48),.30,.65,.32)
brass = swatch("Dulled brass","plaster",(151,124,78),.28,.61,.36)
linen = swatch("Unbleached linen","linen",(174,162,134),.37)
linen_dark = swatch("Ticking","linen",(137,129,111),.34,marks=cloth_pattern)
wool = swatch("Madder brown checked wool","linen",(137,77,65),.48,marks=cloth_pattern)
curtain = swatch("Tobacco heavy drapery","linen",(124,100,78),.46)
runner = swatch("Braided stair runner","linen",(108,68,56),.43,marks=lambda im:woven_border(im,True))
lamp = swatch("Half-lit parchment","linen",(185,145,96),.43,.92,emit=[.104,.057,.024])
tile = swatch("Ivory enamel squares","ceramic",(160,157,138),.41,.55)
paper = swatch("Darkened edge of paper","plaster",(170,154,117),.25)
appliance = swatch("Old grey cream appliance enamel","plaster",(148,152,136),.34,.47,.12)
painted_wood = swatch("Flaking grey-green cabinet paint","wood",(102,115,97),.39)
kettle_dark = swatch("Soot on enamel","plaster",(55,58,44),.24,.55,.12)

def vec(a,b): return tuple(x-y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(a): return tuple(x/(m.sqrt(sum(i*i for i in a)) or 1) for x in a)
def uvauto(point, normal, tiling):
    axis = max(range(3),key=lambda i:abs(normal[i]))
    x,y,z = point
    u,v = ((z,-y),(x,z),(x,-y))[axis]
    return u*tiling,v*tiling
def face(name, typ, verts, uv=None, scale=1):
    n = unit(cross(vec(verts[1],verts[0]),vec(verts[2],verts[0])))
    uv = uv or [uvauto(v,n,scale) for v in verts]
    for j in range(1,len(verts)-1):
        for i in (0,j,j+1):
            meshes[name][typ].append((*verts[i],*n,*uv[i]))
def quad(name,typ,verts,scale=1):
    face(name,typ,verts,scale=scale)
def box(name, typ, c, s, scale=1, rotation=0):
    pts = []
    for x,y,z in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]:
        x,y,z = x*s[0]/2, y*s[1]/2, z*s[2]/2
        pts.append((c[0]+x*m.cos(rotation)+z*m.sin(rotation),c[1]+y,c[2]+z*m.cos(rotation)-x*m.sin(rotation)))
    for poly in [(3,2,1,0),(4,5,6,7),(0,4,7,3),(5,1,2,6),(0,1,5,4),(7,6,2,3)]:
        quad(name,typ,[pts[i] for i in poly],scale)
def rod(name,typ,a,b,r1,r2=None,seg=10,caps=True):
    n = unit(vec(b,a))
    u = unit(cross(n,(1,0,0) if abs(n[0])<.9 else (0,0,1)))
    v = cross(n,u)
    if r2 is None: r2 = r1
    loops = [[tuple(c[j]+rad*(m.cos(k*m.tau/seg)*u[j]+m.sin(k*m.tau/seg)*v[j]) for j in range(3)) for k in range(seg)] for c,rad in ((a,r1),(b,r2))]
    for i in range(seg):
        j=(i+1)%seg
        quad(name,typ,[loops[0][i],loops[0][j],loops[1][j],loops[1][i]],6)
    if caps:
        face(name,typ,list(reversed(loops[0])),scale=6);face(name,typ,loops[1],scale=6)
def profile(n,typ,x,z,rings,seg=12):
    for (y,a),(j,b) in pairwise(rings): rod(n,typ,(x,y,z),(x,j,z),a,b,seg,caps=False)
def ring(n,typ,x,z,y,rad,tube,axis="y",steps=12):
    points = [(x+rad*m.cos(t),y+(rad*m.sin(t) if axis=="z" else 0),z+(rad*m.sin(t) if axis=="y" else 0)) for t in (k*m.tau/steps for k in range(steps+1))]
    for a,b in pairwise(points): rod(n,typ,a,b,tube,seg=5,caps=False)
def soft_grid(n,typ,rows,repeats=(1,1),invert=False,two_sided=False):
    h,w=len(rows),len(rows[0])
    for i in range(h-1):
        for j in range(w-1):
            ids=[(i,j),(i,j+1),(i+1,j+1),(i+1,j)]
            if invert: ids.reverse()
            def side(points): face(n,typ,[rows[y][x] for y,x in points],[(x/(w-1)*repeats[0],y/(h-1)*repeats[1]) for y,x in points])
            side(ids)
            if two_sided: side(list(reversed(ids)))

def export(name):
    # Independent material primitives and named model nodes, rather than one merged room mesh.
    nodes, model, materials, images, textures, buffer_views, accessors = [],[],[],[],[],[],[]
    blob = bytearray()
    def add(raw, target=None):
        at = len(blob)
        blob.extend(raw)
        while len(blob)%4: blob.append(0)
        info = {"buffer":0,"byteOffset":at,"byteLength":len(raw)}
        if target: info["target"]=target
        buffer_views.append(info)
        return len(buffer_views)-1
    def attr(rows):
        n=len(rows[0]); idx=add(b"".join(struct.pack("<"+"f"*n,*row) for row in rows),34962)
        check=list(zip(*rows))
        accessors.append({"bufferView":idx,"componentType":5126,"count":len(rows),"type":f"VEC{n}","min":list(map(min,check)),"max":list(map(max,check))})
        return len(accessors)-1
    used = {typ for mesh in meshes.values() for typ in mesh}
    mids = {}
    for label in mat:
        if label not in used: continue
        data, rough, metal, emit = mat[label]
        mid=len(materials); mids[label]=mid
        images.append({"name":label,"bufferView":add(data),"mimeType":"image/jpeg"})
        textures.append({"source":mid,"sampler":0})
        item={"name":label,"pbrMetallicRoughness":{"baseColorTexture":{"index":mid},"roughnessFactor":rough,"metallicFactor":metal}}
        if emit: item["emissiveFactor"]=emit
        materials.append(item)
    for key, geo in meshes.items():
        prim=[]
        for label, rows in geo.items():
            prim.append({"attributes":{"POSITION":attr([row[:3] for row in rows]),"NORMAL":attr([row[3:6] for row in rows]),"TEXCOORD_0":attr([row[6:] for row in rows])},"material":mids[label],"mode":4})
        nodes.append({"name":key,"mesh":len(model)})
        model.append({"name":key,"primitives":prim})
    g = {"asset":{"version":"2.0","generator":"Xmaschurch native room art"},"scene":0,"scenes":[{"nodes":list(range(len(nodes)))}],"nodes":nodes,"meshes":model,"buffers":[{"byteLength":len(blob)}],"bufferViews":buffer_views,"accessors":accessors,"materials":materials,"images":images,"textures":textures,"samplers":[{"magFilter":9728,"minFilter":9984,"wrapS":10497,"wrapT":10497}]}
    payload=json.dumps(g,separators=(",",":")).encode()
    payload+=b" "*(-len(payload)%4)
    head=struct.pack("<4sII",b"glTF",2,len(payload)+len(blob)+28)
    (out/f"{name}.glb").write_bytes(head+struct.pack("<I4s",len(payload),b"JSON")+payload+struct.pack("<I4s",len(blob),b"BIN\0")+blob)
    meshes.clear()

# The bed is authored from pillow to hem. Sleeper approach from the west, headboard north.
for end, high in [(-1.015,.99),(1.015,.68)]:
    for x in (-.49,.49):
        rod("IronFrame",iron,(x,0.0,end),(x,high,end),.025)
        profile("IronFrame",brass,x,end,[(high-.016,.019),(high+.004,.031),(high+.036,.024),(high+.047,.006)])
    for h in (.26, high-.218):
        rod("IronFrame",iron,(-.49,h,end),(.49,h,end),.019)
    for x in (-.342,-.17,0,.17,.342):
        rod("IronFrame",iron,(x,.279,end),(x,high-.107,end),.010)
    bar = [(-.49,high-.16),(-.34,high-.15),(-.2,high-.11),(0,high-.065),(.2,high-.11),(.34,high-.15),(.49,high-.16)]
    for (x,y),(q,j) in pairwise(bar): rod("IronFrame",iron,(x,y,end),(q,j,end),.018)
for x in (-.482,.482):
    box("IronFrame", iron, (x,.265,0),(.042,.066,2.04),5)
box("Mattress",linen_dark,(0,.334,0),(.971,.135,1.985),1.5)
box("Mattress",linen,(-.002,.407,0),(.963,.028,1.976),1.45)
for z in (-.96,.96):
    rod("MattressWelt",linen,(-.468,.371,z),(.468,.371,z),.007,seg=6)
for x in (-.475,.475):
    rod("MattressWelt",linen,(x,.371,-.96),(x,.371,.96),.007,seg=6)
rows=[]
for i,z in enumerate([-.951,-.900,-.824,-.706,-.608,-.557]):
    row=[]
    for j,x in enumerate([-.405,-.363,-.265,-.077,.115,.30,.399]):
        y=.425 + .135*m.sin(m.pi*i/5)**.65*m.sin(m.pi*j/6)**.45
        row.append((x,y+.002*m.sin(i*1.8+j*2.4),z+.019*x))
    rows.append(row)
soft_grid("Pillow",linen,rows,(1.7,1.2),invert=True,two_sided=True)
rows=[]
for i,z in enumerate([-.507,-.454,-.368,-.17,.06,.31,.53,.75,.925,.992,1.015]):
    row=[]
    for j,x in enumerate([-.504,-.491,-.468,-.395,-.255,-.077,.102,.30,.424,.475,.492,.515]):
        fold = .015*m.sin(j*1.35 + i*.45)+.011*m.cos(j*2.6+i*.8)
        y=.455+fold + .022*m.exp(-((z+.44)/.095)**2)
        if j in (0,11): y-=.12 + .019*m.cos(i*1.42+j*.64)
        if j in (1,10): y-=.045
        if i == 10: y -= .052
        if i == 9: y -= .012
        row.append((x, y, z+.015*m.sin(j*1.92)+(x*.07 if i<4 else 0)))
    rows.append(row)
soft_grid("Quilt",wool,rows,(2,2.2),invert=True,two_sided=True)
for (x,y,z),(u,j,k) in pairwise(rows[0]):
    rod("FoldedLinenEdge",linen,(x,y-.002,z-.004),(u,j-.002,k-.004),.011,seg=7)
export("iron_bed")

# New rectory bedroom visual shell. Named finishes stop at the existing jambs; no new window collision.
def finish_north(x,w,y,h,typ):
    box("NorthWallFinish",typ,(x,y,-8.865),(w,h,.014),.72)
def finish_east(z,w,y,h,typ):
    box("EastWallFinish",typ,(14.863,y,z),(.014,h,w),.72)
for x,w in [(10.005,1.79),(13.99,1.74)]:
    finish_north(x,w,.53,1.02,sage); finish_north(x,w,2.21,2.34,lime)
finish_north(12,2.2,.409,.78,sage); finish_north(12,2.2,2.99,.77,lime)
for z,w in [(-7.95,1.90),(-4.049,1.90)]:
    finish_east(z,w,.53,1.02,sage); finish_east(z,w,2.21,2.34,lime)
finish_east(-6,2,.55,1.06,sage); finish_east(-6,2,2.99,.77,lime)
for name,y,thick,col in [("Skirting",.09,.133,dark),("PictureRail",2.96,.055,dark),("DadoRail",1.036,.061,wood)]:
    if name=="DadoRail":
        spans=[(9.996,1.79),(13.982,1.758)]
    else:
        spans=[(11.994,5.79)]
    for mx,w in spans: box(name,col,(mx,y,-8.843),(w,thick,.046),1.3)
    if name=="DadoRail":
        spans=[(-8,1.79),(-4.05,1.8)]
    else:
        spans=[(-5.989,5.72)]
    for mz,w in spans: box(name,col,(14.841,y,mz),(.046,thick,w),1.3)
    box(name,col,(12.,y,-3.127),(5.76,thick,.044),1.3)
# Boarded partition backing the bed: a restrained wall textile and small wooden cross, not another frame wall.
box("PrayerCross",dark,(14.837,1.93,-4.56),(.041,.445,.058),4)
box("PrayerCross",dark,(14.833,2.01,-4.56),(.041,.057,.250),4)
box("PrayerCross",brass,(14.81,1.996,-4.56),(.009,.156,.025),4)
# A repaired kneeler below the cross: its seating reads as furnishing, not a traverse step.
box("WallKneeler",wood,(14.67,.227,-4.52),(.32,.053,.494),2)
box("WallKneeler",dark,(14.68,.114,-4.32),(.28,.187,.039),2)
box("WallKneeler",dark,(14.68,.114,-4.72),(.28,.187,.039),2)
box("WallKneeler",wool,(14.65,.266,-4.52),(.28,.036,.454),1.5)
# North curtain panels stay clear of the bath story beam. Cloth gathers around a hook.
rod("CurtainRail",iron,(10.63,2.755,-8.70),(13.37,2.755,-8.70),.017,seg=10)
for x in (10.68,13.32):
    rod("CurtainRail",iron,(x,2.752,-8.875),(x,2.752,-8.677),.021)
for k,(edge,width) in enumerate([(10.715,.48),(13.285,-.48)]):
    rows=[]
    for i,t in enumerate([0,.1,.26,.43,.57,.655,.72,.87,1]):
        spread=1-.36*m.exp(-((t-.64)/.21)**2)
        row=[]
        for j in range(13):
            u=j/12
            x=edge+width*u*spread+(width*.105)*m.sin(m.pi*t)
            y=2.724-1.87*t-.035*m.sin(u*4.3)
            z=-8.698+.048*m.sin(2.19*j+.64*t)+.017*m.sin(1.3*j+t*5)
            row.append((x,y,z))
        rows.append(row)
    soft_grid("DrawnDrapery",curtain,rows,(1.2,2),two_sided=True)
    for j in (0,3,6,9,12):
        ring("CurtainHooks",iron,rows[0][j][0],-8.70,2.749,.026,.004,"z",7)
    for (a,b) in pairwise(rows[5]):
        rod("CurtainTie",brass,(a[0],a[1],a[2]+.014),(b[0],b[1],b[2]+.014),.009,seg=6)
# A lowered side shade makes the non-story stained glass a secondary element.
side=[]
for i in range(9):
    t=i/8
    side.append([(14.691-.018*m.cos(j*1.54)*m.sin(t*m.pi/2),2.49-t*.66-.013*m.sin(j*.57),-6.91+j*1.82/16) for j in range(17)])
soft_grid("EastLinenShade",linen_dark,side,(2,1.1),two_sided=True)
rod("EastShadeBatten",dark,(14.685,1.82,-6.955),(14.685,1.82,-5.055),.023)
rod("EastShadeBatten",dark,(14.685,2.49,-6.962),(14.685,2.49,-5.040),.024)
# Thin rug uses a separate edge and actual weave. Does not change walkable floor height.
rx,rz,wx,wz = 12.46,-4.58,.51,1.39
coords=[(rx-wx,.024,rz-wz),(rx-wx,.024,rz+wz),(rx+wx,.024,rz+wz),(rx+wx,.024,rz-wz)]
face("Runner",runner,coords,[(0,0),(0,1),(1,1),(1,0)])
for zz,step in [(rz-wz,-1),(rz+wz,1)]:
    for j in range(24):
        xx=rx-wx+.021+j*(2*wx-.042)/23
        rod("RunnerFringe",linen_dark,(xx,.023,zz),(xx+r.uniform(-.006,.006),.023,zz+step*r.uniform(.013,.034)),.003,seg=4)
# Wash-worn bedside table, lamp and closed pocket prayer book.
cx,cz=14.32,-5.81
for dx in (-.158,.158):
    for dz in (-.16,.16): box("BedsideTable",dark,(cx+dx,.28,cz+dz),(.047,.52,.050),2)
box("BedsideTable",wood,(cx,.516,cz),(.361,.132,.362),1.9)
box("BedsideTable",wood,(cx,.598,cz),(.44,.04,.44),1.9)
box("BedsideTable",dark,(cx-.188,.516,cz),(.026,.093,.321),2)
rod("BedsideTable",brass,(cx-.21,.52,cz),(cx-.238,.52,cz),.018)
lamp_x,lamp_z = 14.365,-5.855
profile("ReadingLamp",brass,lamp_x,lamp_z,[(.618,.081),(.638,.082),(.656,.050),(.694,.032),(.802,.019),(.828,.026)])
profile("ReadingLamp",lamp,lamp_x,lamp_z,[(.814,.143),(.995,.083),(1.011,.078)],14)
profile("ReadingLamp",brass,lamp_x,lamp_z,[(.811,.142),(.819,.143)],14)
profile("ReadingLamp",brass,lamp_x,lamp_z,[(.995,.080),(1.008,.079)],14)
box("BedsideBook",paper,(14.205,.634,-5.698),(.119,.025,.154),2,rotation=-.21)
box("BedsideBook",dark,(14.203,.619,-5.698),(.132,.012,.166),2,rotation=-.21)
box("BedsideBook",dark,(14.203,.651,-5.698),(.132,.012,.166),2,rotation=-.21)
box("BedsideBook",brass,(14.204,.659,-5.697),(.005,.003,.038),2)
box("BedsideBook",brass,(14.204,.659,-5.702),(.024,.003,.006),2)
# Low chest outside the window / E routes, with hand-mended travel case metalwork.
cx,cz=9.68,-7.91
box("LiddedChest",wood,(cx,.258,cz),(.79,.397,.454),1.6)
box("LiddedChest",dark,(cx,.471,cz),(.815,.05,.487),1.6)
for dx in (-.31,.31):
    box("ChestIronwork",iron,(cx+dx,.499,cz),(.062,.008,.482),4)
    box("ChestIronwork",iron,(cx+dx,.258,cz+.229),(.062,.397,.010),4)
box("ChestIronwork",brass,(cx,.431,cz+.237),(.093,.089,.015),4)
ring("ChestIronwork",iron,cx,cz+.252,.421,.023,.005,"z",8)
for dx in (-.31,.31):
    for dz in (-.175,.175): box("LiddedChest",dark,(cx+dx,.041,cz+dz),(.094,.055,.083),2)
# Worn folded coat on the chest, and two pegs with clear attachment into the plaster.
box("FoldedCassock",curtain,(9.61,.55,-7.88),(.39,.097,.277),1.7,rotation=.095)
box("FoldedCassock",linen_dark,(9.65,.598,-7.83),(.305,.047,.151),1.4,rotation=.095)
box("EntryPegs",wood,(9.82,1.79,-8.839),(.61,.093,.041),1.4)
for x in (9.63,9.82,10.01):
    rod("EntryPegs",iron,(x,1.787,-8.832),(x,1.82,-8.744),.013)
export("rectory_bedroom")

# North kitchen work wall: real tile seams, pinned ledge, fitted brackets and a towel below.
box("WashableBacksplash",tile,(12.18,1.135,-2.887),(2.43,.69,.025),.31)
box("WorkShelf",wood,(12.18,1.726,-2.752),(1.92,.052,.266),1.35)
box("WorkShelf",dark,(12.18,1.75,-2.884),(1.922,.129,.046),1.35)
for x in (11.48,12.87):
    box("ShelfBrackets",iron,(x,1.623,-2.870),(.036,.19,.023),4)
    rod("ShelfBrackets",iron,(x,1.55,-2.849),(x,1.701,-2.663),.016,seg=5)
# Stack of mismatched (seldom used) plates and an enameled kettle.
for k in range(3):
    x,z=11.48+k*.023,-2.739+k*.004
    y=1.752+k*.022
    profile("PlateStack",tile,x,z,[(y,.064),(y+.011,.092),(y+.023,.113),(y+.025,.111)],14)
    rod("PlateStack",tile,(x,y+.012,z),(x,y+.014,z),.093,seg=14)
    profile("PlateStack",enamel,x,z,[(y+.023,.111),(y+.026,.110)],14)
x,z=12.83,-2.742
profile("Kettle",enamel,x,z,[(1.752,.083),(1.78,.098),(1.85,.104),(1.926,.063),(1.936,.064)],14)
profile("Kettle",kettle_dark,x,z,[(1.749,.082),(1.772,.092),(1.777,.098),(1.779,.097)],14)
rod("Kettle",enamel,(x-.082,1.807,z),(x-.164,1.89,z+.015),.027,.02)
rod("Kettle",enamel,(x-.164,1.89,z+.015),(x-.177,1.927,z+.021),.020,.017)
rod("Kettle",brass,(x,1.927,z),(x,1.959,z),.020,.015)
arc=[(x+.103*m.cos(a),1.856+.145*m.sin(a),z) for a in (m.pi*k/16 for k in range(17))]
for a,b in pairwise(arc): rod("Kettle",iron,a,b,.009,seg=5)
rod("TowelRail",iron,(11.20,1.425,-2.852),(11.68,1.425,-2.852),.012)
for x in (11.20,11.68): rod("TowelRail",iron,(x,1.425,-2.892),(x,1.425,-2.851),.015)
rows=[[(11.239+j*.037,1.417-i*.045+.008*m.sin(j*.97+i),-2.831+.016*m.sin(j*2.23)+.003*i) for j in range(11)] for i in range(8)]
soft_grid("KitchenTowel",linen_dark,rows,(1.2,1),two_sided=True)
# Prep board hugs the existing bread reserve without modifying item/script offsets.
box("BreadBoard",wood,(12.689,.800,-2.399),(.39,.018,.50),1.7,rotation=.02)
# Salvaged scuffed cold cabinet (original UV weathering, period handle and two visible doors).
cx,cz=14.318,2.049
box("FridgeCabinet",appliance,(cx,.827,cz),(.64,1.551,.723),1.6)
box("FridgeKickplate",iron,(cx,.074,cz),(.623,.104,.676),2.2)
box("FridgeTopEnamel",appliance,(cx,1.618,cz),(.655,.056,.73),1.6)
box("FridgeGaskets",iron,(cx-.327,.861,cz),(.023,1.435,.681),2.0)
for y,h in [(.633,1.012),(1.398,.394)]:
    box("FridgeDoors",appliance,(cx-.346,y,cz),(.048,h,.69),1.5)
    for z in (-.308,.308):
        box("FridgeDoorTrim",appliance,(cx-.365,y,cz+z),(.027,h-.034,.061),1.9)
for y in (1.01,1.29):
    for q in (0,.15):
        rod("FridgeHandle",brass,(cx-.369,y+q,cz+.234),(cx-.411,y+q,cz+.234),.012,seg=6)
    rod("FridgeHandle",iron,(cx-.411,y,cz+.234),(cx-.411,y+.15,cz+.234),.010,seg=7)
for i in range(6):
    box("FridgeSideVent",iron,(cx+.123,.223+i*.036,cz-.363),(.136,.013,.005),2)
# Storage on the open side towards the aisle. Nothing is dropped into the walk lane.
cx,cz=14.548,-2.235
for y in (.12,.62,1.105,1.61,1.80):
    box("PantryShelves",wood,(cx-.038,y,cz),(.46,.052,.892),1.35)
for z in (cz-.445,cz+.445):
    box("PantryCarcass",painted_wood,(cx-.021,.949,z),(.496,1.76,.041),1.5)
box("PantryBack",painted_wood,(cx+.22,.951,cz),(.03,1.76,.890),1.4)
for y,h in [(.332,.341),(1.711,.131)]:
    box("PantryApron",painted_wood,(cx-.246,y,cz),(.043,h,.862),1.2)
    rod("PantryApron",brass,(cx-.27,y,cz),(cx-.294,y,cz),.018)
for j,(x,z,h,color) in enumerate([(14.42,-2.43,.156,tile),(14.37,-2.22,.101,kettle_dark),(14.43,-2.08,.212,enamel)]):
    rod("DryGoods",color,(x,1.131,z),(x,1.131+h,z),.059,seg=10)
    rod("DryGoods",iron,(x,1.131+h,z),(x,1.144+h,z),.061,seg=10)
# Folded, unbranded table linen occupies just the used place.
box("DiningCloth",linen_dark,(13.27,.833,1.65),(.37,.013,.249),1.32,rotation=-.055)
export("kitchen_workwall")
