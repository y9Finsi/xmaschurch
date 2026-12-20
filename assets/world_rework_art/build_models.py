"""Rebuild original game-ready PSX models with Blender:
 /Applications/Blender.app/Contents/MacOS/Blender -b -P build_models.py
All geometry is generated here; no third-party model is imported.
"""
import bpy
import math as m
import random
from pathlib import Path
from mathutils import Vector

OUT = Path(__file__).resolve().parent
R = random.Random(842)
P = []
A = m.tau
def V(coords):
    x,h,f=coords
    return Vector((x,-f,h))

def mat(name, rgb, rough=.88, metal=0., glow=0.):
    old = bpy.data.materials.get(name)
    if old: return old
    t = bpy.data.materials.new(name)
    t.diffuse_color = (*rgb,1)
    t.use_nodes = True
    b = t.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*rgb,1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if glow:
        b.inputs["Emission Color"].default_value=(*rgb,1)
        b.inputs["Emission Strength"].default_value=glow
    return t
def set_mat(o,t):
    o.data.materials.append(t)
    P.append(o)
    return o
def mesh(n, vs, fs, t):
    me=bpy.data.meshes.new(n)
    me.from_pydata([V(v) for v in vs],[],fs)
    me.update()
    o=bpy.data.objects.new(n,me)
    bpy.context.collection.objects.link(o)
    return set_mat(o,t)
def box(n,p,size,t, bevel=.0,angle=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=V(p))
    o=bpy.context.object; o.name=n; o.dimensions=(size[0],size[2],size[1])
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.rotation_euler[2]=angle
    if bevel:
        b=o.modifiers.new("Worn edges","BEVEL"); b.width=bevel; b.segments=1
        bpy.ops.object.modifier_apply(modifier=b.name)
    return set_mat(o,t)
def gem(n,p,size,t, seg=10,rings=6,tilt=0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=rings,radius=1, location=V(p))
    o=bpy.context.object; o.name=n; o.scale=(size[0]*.5,size[2]*.5,size[1]*.5);o.rotation_euler[1]=tilt
    return set_mat(o,t)
def beam(n,a,b,r1,r2,t, sides=8):
    x,z=V(a),V(b); d=z-x
    bpy.ops.mesh.primitive_cone_add(vertices=sides,radius1=r1,radius2=r2,depth=d.length,location=(x+z)*.5)
    o=bpy.context.object; o.name=n; o.rotation_mode='QUATERNION'; o.rotation_quaternion=d.to_track_quat('Z','Y')
    return set_mat(o,t)
def loft(n,rings,t,sides=12,fold=.07):
    """Rings: centre x, height, signed front, x radius, depth radius."""
    vs=[]; fs=[]
    for j,(x,h,f,rx,rf) in enumerate(rings):
        for i in range(sides):
            a=A*i/sides
            amp=1+fold*m.sin(a*5+j*.42)+fold*.5*m.cos(a*7-j*.76)
            vs.append((x+rx*m.cos(a)*amp,h+(fold*.045*m.sin(a*3+j)),f+rf*m.sin(a)*amp))
    for j in range(len(rings)-1):
        for i in range(sides):
            k=j*sides+i; q=j*sides+(i+1)%sides
            fs.append((k,q,q+sides,k+sides))
    fs.extend((tuple(reversed(range(sides))), tuple(range((len(rings)-1)*sides,len(rings)*sides))))
    return mesh(n,vs,fs,t)
def wing_plate(n, pts, d, t):
    # outline: x, height, depth; preserve an uneven edge. Closed front/back.
    k=len(pts); cx=sum(p[0] for p in pts)/k; ch=sum(p[1] for p in pts)/k; cf=sum(p[2] for p in pts)/k
    vs=list(pts)+[(x,h,f-d) for x,h,f in pts]+[(cx,ch,cf+d*.3),(cx,ch,cf-d)]
    fs=[]
    for i in range(k):
        j=(i+1)%k; fs += [(i,j,k*2),(j+k,i+k,k*2+1),(j,i,k+i,k+j)]
    return mesh(n,vs,fs,t)
def export(name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in P: o.select_set(True)
    bpy.context.view_layer.objects.active=P[0]
    bpy.ops.object.join()
    o=bpy.context.object; o.name=name
    # Join stores geometry in the first object's coordinates: make transform identity
    # and reset pivot to the authoring origin without moving vertices.
    bpy.context.scene.cursor.location=(0,0,0)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
    me=o.data
    layer=me.color_attributes.new(name="Weathering", type='BYTE_COLOR', domain='POINT')
    # GlTF exports the active vertex-color layer; broad mottled wear without a bitmap.
    me.color_attributes.active_color=layer
    for i,v in enumerate(me.vertices):
        x,y,z=v.co
        mask=m.sin(x*10.03+y*7.97+z*6.4)*m.cos(y*6.78+z*10.9)
        b=.87+.085*mask+.025*m.sin(x*53.37+y*41.21+z*47.73)
        layer.data[i].color=(b, b*.988, b*.962,1)
    print(f"ART {name}: {len(me.vertices)} vertices, {sum(len(p.vertices)-2 for p in me.polygons)} tris")
    bpy.ops.export_scene.gltf(filepath=str(OUT/(name+".glb")),export_format='GLB',use_selection=True,export_cameras=False,export_lights=False,export_vertex_color='ACTIVE')
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False); P.clear()

bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)

stone=mat("Aged limestone",(.51,.48,.405))
stone_low=mat("Weathered limestone",(.415,.385,.32))
robe=mat("Carved linen",(.49,.455,.38))
skin=mat("Carved face",(.50,.463,.391))
hair=mat("Recessed stone hair",(.425,.387,.316))
cross=mat("Warm carved stone",(.435,.365,.265))
wood=mat("Blackened oak",(.17,.091,.045))
oven=mat("Seasoned cast iron",(.099,.084,.068),.76,.12)
steel=mat("Rim of worked iron",(.153,.136,.114),.72,.22)
soot=mat("Soot",(.044,.033,.026))
ash=mat("Hearth ash",(.25,.208,.172))
wool=mat("Russet blanket",(.145,.069,.052))
wool_edge=mat("Blanket hem",(.206,.116,.078))
cotton=mat("Yellowed ticking",(.50,.402,.285))

def angel():
    box("Lower stone cap",(0,.085,0),(1.92,.17,.92),stone_low,.032)
    box("Weather-drip moulding",(0,.20,.01),(1.76,.10,.78),stone,.022)
    loft("Folded skirt",[(.07,.244,.02,.45,.23),(.047,.37,.052,.44,.24),(.04,.60,.02,.37,.22),(.009,.85,.01,.26,.18),(-.055,1.05,.033,.22,.145)],robe,18,.19)
    loft("Draped upper body",[(-.055,.94,.03,.22,.145),(-.091,1.17,.02,.235,.14),(-.10,1.38,-.012,.30,.17),(-.089,1.49,-.042,.21,.13),(-.075,1.54,-.018,.12,.12)],robe,18,.14)
    gem("Stone head",(-.115,1.70,.025),(.265,.35,.25),skin,14,8,-.16)
    gem("Wavy stone hair mass",(-.13,1.745,-.055),(.28,.355,.249),hair,14,8,-.16)
    gem("Blunted nose",(-.125,1.704,.146),(.062,.105,.052),skin,8,4,-.14)
    gem("Lower lip and chin",(-.119,1.641,.127),(.09,.064,.045),skin,8,4)
    for s in [-1,1]:
        for j in range(3):
            gem("Individual lock",(-.12+s*(.102+.008*j),1.66+j*.038,-.047+j*.029),(.103,.127,.11),hair,8,4,s*.15)
        for j in range(8):
            k=j/7
            ax=s*(.175+.54*k); az=1.43-.16*k+.29*m.sin(k*m.pi*.79); af=-.105-.18*k
            bx=s*(.37+.55*k); bz=.57+.48*k; bf=-.27-.21*k
            dx=s*.077
            wing_plate("Long scalloped pinion",[(ax,az,af),(ax+dx,az+.058,af-.012),(bx+dx,bz+.14,bf),(bx,bz,bf-.026),(bx-dx*.32,bz+.095,bf),(ax-dx*.42,az-.14,af)],.048,stone if j%3 else stone_low)
        for j in range(6):
            k=j/5
            ax=s*(.17+.57*k); az=1.47+.225*m.sin(k*2.18); f=-.07-.16*k
            wing_plate("Layered wing covert",[(ax,az,f),(ax+s*.12,az+.035,f-.045),(ax+s*.18,az-.13,f-.1),(ax+s*.095,az-.28,f-.065),(ax-s*.032,az-.20,f+.005)],.052,stone)
    beam("Bent right sleeve",(.11,1.40,.01),(.31,1.08,.18),.12,.093,robe,10)
    beam("Right forearm",(.31,1.08,.18),(.43,1.32,.36),.087,.051,robe,10)
    beam("Bent left sleeve",(-.33,1.38,.03),(-.28,1.20,.25),.109,.079,robe,10)
    beam("Left forearm",(-.28,1.20,.25),(.34,1.06,.43),.073,.056,robe,10)
    for p in [(.397,1.08,.446),(.426,1.32,.448)]:
        gem("Hands around the stem",p,(.13,.113,.104),skin,10,5)
    box("Cross upright",(.412,1.235,.391),(.126,2.04,.145),cross,.018)
    box("Cross head",(.412,1.898,.397),(.70,.127,.143),cross,.017)
    box("Worn joinery block",(.412,.288,.39),(.247,.088,.214),stone,.015)
    export("gable_angel")

def altar():
    gild=mat("Oxidized ochre paint",(.43,.269,.123))
    pale=mat("Carved flesh in worn paint",(.52,.321,.193))
    sadh=mat("Dark oil-stained hair",(.116,.058,.028))
    linen=mat("Old pale loincloth",(.57,.49,.35))
    c=.06
    box("Cross foot and shaft",(0,1.075,0),(.21,2.15,.143),wood,.014)
    box("Joined cross-arm",(0,1.565,.003),(1.48,.192,.151),wood,.012)
    box("Gold-leaf ghost of upper plaque",(0,1.89,.08),(.292,.115,.032),gild,.012)
    loft("Contoured chest and abdomen",[(.024,1.015,.143,.117,.055),(.008,1.126,.151,.093,.071),(-.016,1.235,.148,.123,.075),(-.018,1.335,.152,.15,.069),(-.012,1.415,.136,.134,.054),(.017,1.46,.127,.070,.05)],pale,14,.065)
    beam("Tilted neck",(.02,1.439,.146),(.068,1.527,.193),.049,.045,pale,10)
    gem("Bow of the face",(.078,1.582,.207),(.159,.227,.157),pale,14,8,.23)
    gem("Swept hair",(.072,1.633,.154),(.169,.156,.193),sadh,12,7,.17)
    gem("Beard",(.093,1.515,.244),(.111,.095,.074),sadh,10,5,.23)
    gem("Facial ridge",(.091,1.581,.279),(.039,.067,.032),pale,8,5,.24)
    for s in [-1,1]:
        a=(.137*s,1.401,.145); b=(.370*s,1.477+.019*s,.13); d=(.56*s,1.558+.016*s,.104)
        beam("Upper arm",a,b,.047,.034,pale,10)
        gem("Elbow",b,(.07,.066,.068),pale,9,5)
        beam("Tapered forearm",b,d,.037,.023,pale,10)
        gem("Carved palm",(.603*s,d[1]+.008,.109),(.124,.071,.061),pale,10,5,s*.21)
        box("Wrought peg",(.604*s,d[1]+.005,.147),(.027,.025,.011),gild,.005)
    loft("Asymmetric wrapped loincloth",[(.044,.912,.16,.137,.057),(.024,.969,.156,.13,.073),(.013,1.041,.151,.12,.064),(.016,1.093,.153,.116,.058)],linen,14,.19)
    wing_plate("Hanging folded edge",[(-.105,1.034,.204),(-.14,.951,.184),(-.096,.85,.204),(-.063,.903,.22),(-.052,.989,.234)],.021,linen)
    for pts in [((-.037,.95,.15),(-.034,.720,.185),(.026,.498,.119)),((.086,.936,.17),(.098,.70,.20),(.036,.503,.172))]:
        a,b,d=pts
        beam("Thigh",a,b,.054,.036,pale,10)
        gem("Knee",b,(.073,.099,.074),pale,10,6)
        beam("Faceted calf",b,d,.037,.024,pale,10)
        gem("Foot", (d[0],.47,d[2]+.04),(.059,.134,.102),pale,10,5)
    box("Footrest",(0,.419,.064),(.22,.061,.21),wood,.01)
    export("altar_crucifix")

def stove():
    box("Ash hearth plate",(0,.019,0),(.87,.038,.86),ash,.013)
    for s in [-1,1]:
        for f in [-.28,.26]:
            box("Cast feet",(s*.308,.094,f),(.11,.148,.113),oven,.015)
    box("Rounded iron firebox",(0,.48,0),(.757,.713,.685),oven,.052)
    box("Rim at stovetop",(0,.852,-.012),(.813,.065,.724),steel,.021)
    box("Recessed ash drawer",(0,.27,.346),(.53,.153,.066),steel,.018)
    box("Ash vent front",(0,.285,.382),(.44,.072,.019),soot,.006)
    for s in range(-4,5):
        box("Short vent bars",(s*.043,.284,.396),(.016,.054,.018),oven,.003)
    box("Cast fire door bezel",(0,.56,.348),(.555,.355,.066),steel,.028)
    box("Lipped fire door",(0,.557,.386),(.48,.282,.042),oven,.025)
    box("Sooted fire seal",(0,.554,.410),(.375,.186,.009),soot,.011)
    for h in [.49,.628]:
        beam("Hinge",(-.242,h-.044,.411),(-.242,h+.044,.411),.023,.023,steel,8)
    beam("Door lever",(.17,.557,.433),(.292,.557,.433),.014,.019,steel,8)
    for idx in range(16):
        j=idx%4; k=idx//4
        x=(j-1.5)*.152+R.uniform(-.026,.026); f=(k-1.5)*.128+R.uniform(-.021,.021)
        gem("Rough heater stone",(x,.91+R.random()*.084,f),(.13+R.random()*.08,.115+R.random()*.09,.128+R.random()*.07),ash if idx%3 else stone_low,6,4,R.uniform(-.5,.5))
    beam("Flue collar",(.10,.907,-.225),(.10,1.029,-.225),.112,.095,steel,10)
    beam("Soot-dark flue",(.10,1.005,-.225),(.10,2.52,-.225),.083,.083,oven,10)
    for h in [1.28,1.88,2.47]:
        beam("Pipe joint",(.10,h-.025,-.225),(.10,h+.025,-.225),.09,.09,steel,10)
    export("bath_stove")

def bed():
    for x in [-.443,.443]:
        box("Oiled side rail",(x,.275,0),(.097,.173,1.904),wood,.012)
        for z in [-.926,.923]:
            box("Square bed leg",(x,.228,z),(.111,.438,.11),wood,.014)
        box("Headboard post",(x,.592,-.922),(.104,.49,.104),wood,.012)
    for z in [-.924,.924]:
        box("Cross stretcher",(0,.288,z),(.855,.168,.094),wood,.01)
    for h in [.57,.72]:
        box("Fitted wood headboard",(0,h,-.922),(.847,.128,.073),wood,.012)
    box("Thin mattress with rolled corners",(0,.443,0),(.94,.198,1.838),cotton,.032)
    box("Mattress welt",(0,.466,0),(.945,.023,1.847),wool_edge,.009)
    # quilt falls under gravity at the near end and sides; fewer than 200 tris.
    vs=[]
    xs=[-.51,-.475,-.411,-.24,0,.23,.408,.473,.52]
    for j,z in enumerate([-.49,-.445,-.304,-.119,.104,.33,.584,.785,.871,.947]):
        for i,x in enumerate(xs):
            edge=max(0,abs(x)-.408)*1.22
            end=max(0,z-.827)*1.06
            h=.568 + .018*m.sin(x*22+z*8)+.01*m.cos(z*18-x*5)-edge-end
            vs.append((x,h,z))
    n=len(xs); fs=[]
    for j in range(9):
        for i in range(n-1):
            k=j*n+i; fs.append((k,k+1,k+n+1,k+n))
    blanket=mesh("Uneven folded woollen blanket",vs,fs,wool)
    mod=blanket.modifiers.new("Flannel thickness","SOLIDIFY");mod.thickness=.018
    bpy.ops.object.select_all(action="DESELECT");blanket.select_set(True);bpy.context.view_layer.objects.active=blanket
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for i in range(n-1):
        a=vs[i]; b=vs[i+1]; beam("Folded exposed edge",a,b,.017,.017,wool_edge,6)
    gem("Soft single pillow",(.022,.58,-.67),(.63,.145,.32),cotton,12,7,-.035)
    export("single_bed")

if __name__=="__main__":
    angel(); altar(); stove(); bed()

