#!/usr/bin/env python3
"""Build local finish maps from pinned inputs. No network access.

Usage:
  python3 tools/build_final_world_relief.py <sources/> <project>
Paths and hashes are in docs/final_world/provenance.json. Inputs are neither
copied to the game nor read as heights. Pillow is the only dependency.
"""
from hashlib import md5, sha256
from io import BytesIO
import json, math, struct, sys, zipfile
from pathlib import Path
from PIL import Image, ImageOps

sources, project = map(Path, sys.argv[1:])
manifest_path = project / "docs/final_world/provenance.json"
old = json.loads(manifest_path.read_text()) if manifest_path.is_file() else {}
manifest = {}
texture_dir = project / "assets/textures/final_world"
texture_dir.mkdir(parents=True, exist_ok=True)

POLY = [
    ("dark_wood", "dark_wood", 256),
    ("rusty_iron", "rusty_iron", 128),
    ("painted_plaster_wall", "rectory_plaster", 256),
    ("wood_table_worn", "rectory_wood", 256),
    ("rough_linen", "rectory_linen", 256),
    ("rounded_square_tiled_wall", "rectory_tile", 256),
    ("painted_wooden_bench", "painted_bench", 256),
    ("wooden_bucket_01", "wooden_bucket", 256),
    ("wooden_spoon", "wooden_ladle", 256),
]
AMBIENT = [
    ("Metal013", "bronze", 128),
    ("Metal050C", "tin", 128),
    ("Leather014", "leather", 128),
    ("Snow004", "slush", 128),
]

def pixels(raw, size):
    # Filter tangent components linearly in image space, then renormalize to
    # keep unit normals at the new resolution (not gamma-space color data).
    im = ImageOps.fit(Image.open(BytesIO(raw)).convert("RGB"), (size, size), Image.Resampling.LANCZOS)
    return normal_image(size, ((r/127.5-1, g/127.5-1, max(.05, b/127.5-1)) for r,g,b in im.getdata()))

def normal_image(size, vectors):
    im = Image.new("RGB", (size,size))
    data = []
    for v in vectors:
        magnitude = math.sqrt(sum(x*x for x in v))
        data.append(tuple(round(127.5*(1+max(-1,min(1,x/magnitude)))) for x in v))
    im.putdata(data)
    return im

def write(label, img, info):
    p = texture_dir / f"{label}_n.png"
    img.save(p, optimize=True)
    record = dict(info, px=img.width, sha256=sha256(p.read_bytes()).hexdigest())
    if label in old:
        # A rebuild must use the reviewed source, not a same-named new version.
        for key in ("input_sha256", "archive_sha256", "upstream_md5"):
            if key in old[label] and old[label][key] != record.get(key):
                raise ValueError(f"{label}: input no longer matches {key}")
    manifest[label] = record

for asset,label,size in POLY:
    raw = (sources/f"{asset}_nor_gl_1k.jpg").read_bytes()
    listing = json.loads((sources/f"{asset}.json").read_text())
    md = listing[next(k for k in listing if k.lower()=="nor_gl")]["1k"]["jpg"]
    assert md5(raw).hexdigest()==md["md5"], asset
    write(label, pixels(raw,size), dict(license="CC0-1.0", asset=f"https://polyhaven.com/a/{asset}", url=md["url"], file=f"{asset}_nor_gl_1k.jpg", upstream_md5=md["md5"], input_sha256=sha256(raw).hexdigest()))

for asset,label,size in AMBIENT:
    arc = sources/f"{asset}_1K-JPG.zip"
    with zipfile.ZipFile(arc) as z:
        name = f"{asset}_1K-JPG_NormalGL.jpg"
        raw = z.read(name)
    write(label, pixels(raw,size), dict(license="CC0-1.0", asset=f"https://ambientcg.com/view?id={asset}", url=f"https://ambientcg.com/get?file={arc.name}", file=name, archive_sha256=sha256(arc.read_bytes()).hexdigest(), input_sha256=sha256(raw).hexdigest()))

# An authored shallow bevel, keyed to the existing flagstone tile boundaries:
# seam y=0,64 in a 128px tile, x=0,64 in the upper row and x=32,96 below.
# High-frequency stains and baked contrast in the diffuse map never enter it.
size=128
def height(x,y):
    dy = abs((y+32)%64-32)
    offset = 0 if (y%128)<64 else 32
    dx = abs((x-offset+32)%64-32)
    t = max(0,min(1,(min(dx,dy)-.30)/3.2))
    return .8*t*t*(3-2*t)
write("temple_flags", normal_image(size, (
    (-(height(x+1,y)-height(x-1,y))*.5,
      (height(x,y+1)-height(x,y-1))*.5, 1.0)
    for y in range(size) for x in range(size)
)), dict(source="New shallow bevel at the existing staggered flagstone joints; no color-derived relief."))

def correct_bucket_basis(g, raw):
    """Repair the existing bucket tangent/winding shading, not world geometry.

    Preserve the original positions, UV, triangle order and instance transforms.
    Duplicate only the corners of the two backward-normal triangles so that
    their neighboring smoothing groups keep their original vertex normals.
    """
    binary=bytearray(raw)
    def read(idx, fmt):
        a=g["accessors"][idx]
        bv=g["bufferViews"][a["bufferView"]]
        width=struct.calcsize("<"+fmt)
        stride=bv.get("byteStride",width)
        start=bv.get("byteOffset",0)+a.get("byteOffset",0)
        return [struct.unpack_from("<"+fmt,binary,start+stride*i) for i in range(a["count"])]
    def write(rows,fmt,component,kind,target,bounds=None):
        rows=list(rows)
        start=len(binary)
        one=struct.Struct("<"+fmt)
        binary.extend(b"".join(one.pack(*v) for v in rows))
        g["bufferViews"].append({"buffer":0,"byteOffset":start,"byteLength":len(binary)-start,"target":target})
        binary.extend(bytes((-len(binary))%4))
        a={"bufferView":len(g["bufferViews"])-1,"componentType":component,"count":len(rows),"type":kind}
        if bounds:
            a.update(min=bounds["min"],max=bounds["max"])
        g["accessors"].append(a)
        return len(g["accessors"])-1
    def diff(a,b): return tuple(x-y for x,y in zip(a,b))
    def plus(a,b): return tuple(x+y for x,y in zip(a,b))
    def mul(a,k): return tuple(v*k for v in a)
    def dot(a,b): return sum(x*y for x,y in zip(a,b))
    def cross(a,b):
        return a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]
    def unit(a):
        n=math.sqrt(dot(a,a))
        return mul(a,1/n) if n>1e-12 else (0.,0.,0.)
    for m in g["meshes"]:
        for p in m["primitives"]:
            as_=p["attributes"]
            if "TANGENT" in as_:  # idempotent on the reviewed binary
                continue
            assert set(as_)=={"POSITION","NORMAL","TEXCOORD_0"}
            pos=read(as_["POSITION"],"3f")
            nor=read(as_["NORMAL"],"3f")
            uv=read(as_["TEXCOORD_0"],"2f")
            ids=[x[0] for x in read(p["indices"],"H")]
            original_count=len(pos)
            for k in range(0,len(ids),3):
                ii,jj,ll=ids[k:k+3]
                travel=[nor[v] for v in (ii,jj,ll)]
                plane=unit(cross(diff(pos[jj],pos[ii]),diff(pos[ll],pos[ii])))
                if dot(plane,unit(plus(plus(*travel[:2]),travel[2]))) < -.05:
                    for offset,j in enumerate((ii,jj,ll)):
                        ids[k+offset]=len(pos)
                        pos.append(pos[j]); nor.append(plane); uv.append(uv[j])
            t0=[(0.,0.,0.)]*len(pos); t1=t0.copy()
            for k in range(0,len(ids),3):
                a,c,e=ids[k:k+3]
                edge1,edge2=diff(pos[c],pos[a]),diff(pos[e],pos[a])
                u1,v1=diff(uv[c],uv[a]); u2,v2=diff(uv[e],uv[a])
                d=u1*v2-u2*v1
                if abs(d)<1e-12: continue
                u=unit(mul(diff(mul(edge1,v2),mul(edge2,v1)),1/d))
                v=unit(mul(diff(mul(edge2,u1),mul(edge1,u2)),1/d))
                for n in (a,c,e):
                    t0[n]=plus(t0[n],u); t1[n]=plus(t1[n],v)
            frames=[]
            for n,t,v in zip(nor,t0,t1):
                local=unit(diff(t,mul(n,dot(n,t))))
                if dot(local,local)<.98:
                    local=unit(cross(n,(0.,1.,0.) if abs(n[1])<.85 else (1.,0.,0.)))
                frames.append((*local,-1.0 if dot(cross(n,local),v)<0 else 1.0))
            if len(pos)!=original_count:
                as_["POSITION"]=write(pos,"3f",5126,"VEC3",34962,g["accessors"][as_["POSITION"]])
                as_["NORMAL"]=write(nor,"3f",5126,"VEC3",34962)
                as_["TEXCOORD_0"]=write(uv,"2f",5126,"VEC2",34962)
                p["indices"]=write(((x,) for x in ids),"H",5123,"SCALAR",34963)
            as_["TANGENT"]=write(frames,"4f",5126,"VEC4",34962)
    g["buffers"][0]["byteLength"]=len(binary)
    return bytes(binary)


def patch_glb(path, assignments, primitive_material=None, restored_orm=None):
    original=path.read_bytes()
    assert original[:4]==b"glTF"
    jlen=struct.unpack_from("<I",original,12)[0]
    g=json.loads(original[20:20+jlen])
    is_raw=original[28+jlen:]
    if path.stem in ("bucket", "mitten"):
        is_raw=correct_bucket_basis(g,is_raw)
    if primitive_material:
        name,old_name,new_name=primitive_material
        if not any(m["name"]==new_name for m in g["materials"]):
            parent = next(m for m in g["materials"] if m["name"]==old_name)
            g["materials"].append(dict(parent, name=new_name))
            mi=len(g["materials"])-1
            for mesh in g["meshes"]:
                if mesh["name"]==name:
                    for prim in mesh["primitives"]:
                        if g["materials"][prim["material"]]["name"]==old_name:
                            prim["material"]=mi
    import os
    def texture_uri(file,source):
        uri=os.path.relpath(texture_dir/file,path.parent)
        im=next((i for i,value in enumerate(g["images"]) if value.get("uri")==uri),-1)
        if im<0:
            im=len(g["images"])
            g["images"].append({"name":Path(file).stem,"uri":uri})
        tx=next((i for i,value in enumerate(g["textures"]) if value.get("source")==im),-1)
        if tx<0:
            tx=len(g["textures"])
            texture={"source":im}
            if g.get("samplers"):
                # Same filtering/address mode as the matching albedo.
                albedo = source["pbrMetallicRoughness"].get("baseColorTexture",{}).get("index",0)
                texture["sampler"]=g["textures"][albedo].get("sampler",0)
            g["textures"].append(texture)
        return tx
    for material,label,strength in assignments:
        source = next(m for m in g["materials"] if m.get("name")==material)
        source["normalTexture"]=dict(index=texture_uri(f"{label}_n.png", source),scale=strength)
        if restored_orm==label:
            shader = source["pbrMetallicRoughness"]
            shader["metallicRoughnessTexture"]={"index":texture_uri(f"{label}_orm.png",source)}
            shader["roughnessFactor"]=1.0
            shader["metallicFactor"]=1.0
    payload=json.dumps(g,ensure_ascii=False,separators=(",",":")).encode()
    payload+=b" "*(-len(payload)%4)
    path.write_bytes(struct.pack("<4sII", b"glTF",2,len(payload)+len(is_raw)+28)
                     +struct.pack("<I4s",len(payload),b"JSON")+payload
                     +struct.pack("<I4s",len(is_raw),b"BIN\0")+is_raw)

def embedded_maps(path):
    packed=path.read_bytes()
    header=struct.unpack_from("<I",packed,12)[0]
    g=json.loads(packed[20:20+header])
    data=packed[28+header:]
    m=g["materials"][0]
    def read(state):
        t=g["textures"][state["index"]]
        for ext in ("EXT_texture_webp","KHR_texture_basisu"):
            if ext in t.get("extensions",{}):
                t=t["extensions"][ext]
                break
        v=g["bufferViews"][g["images"][t["source"]]["bufferView"]]
        start=v.get("byteOffset",0)
        return data[start:start+v["byteLength"]]
    return packed,read(m["normalTexture"]),read(m["pbrMetallicRoughness"]["metallicRoughnessTexture"])

COR = [
    ("cabin_door","SM_Cabin_Door_Realistic_Low","M_Cabin_Door_Realistic_Low",.23),
    ("firewood","SM_Firewood_Pile_Realistic_Low","M_Firewood_Pile_Realistic_Low",.24),
    ("woodshed","SM_LeanTo_Wood_Realistic_Low","M_LeanTo_Wood_Realistic_Low",.24),
    ("yard_branch","SM_Dead_Log_Realistic_Low","M_Dead_Log_Realistic_Low",.18),
    ("yard_drift","SM_SnowDrift_Realistic_Low","M_SnowDrift_Realistic_Low",.12),
]
PROP_MAPS = [
    ("bench","painted_wooden_bench","painted_bench",.24,0.0),
    ("bucket","wooden_bucket_01","wooden_bucket",.20,.27),
    ("ladle","wooden_spoon","wooden_ladle",.21,0.0),
]
def pack_orm(label, raw, size, license_info, roughness_base, roughness_blend, metallic):
    # Published ARM or ORM stores occlusion/roughness/metal in R/G/B.
    # Keep the previous PSX roughness as the centre; use the original
    # map's local variation without full photoreal highlights.
    im=ImageOps.fit(Image.open(BytesIO(raw)).convert("RGB"),(size,size),Image.Resampling.LANCZOS)
    image=Image.new("RGB",im.size)
    image.putdata([(255,round((1-roughness_blend)*roughness_base*255+roughness_blend*g),round(metallic*b))
                   for _,g,b in im.getdata()])
    f=texture_dir/f"{label}_orm.png"
    image.save(f,optimize=True)
    manifest[label+"_orm"]=dict(license_info,px=size,sha256=sha256(f.read_bytes()).hexdigest(),
                                input_sha256=sha256(raw).hexdigest(),channels="R neutral (no extra AO); G roughness; B metalness")

room = project / "assets/world_rework_art/house_rooms"
patch_glb(room/"rectory_bedroom.glb", [
    ("Flaked warm limewash","rectory_plaster",.21),
    ("Old grey olive oil paint","rectory_plaster",.13),
    ("Smoked scrubbed pine","rectory_wood",.23),
    ("Rubbing on dark stained pine","rectory_wood",.21),
    ("Ticking","rectory_linen",.13),
    ("Madder brown checked wool","rectory_linen",.19),
    ("Tobacco heavy drapery","rectory_linen",.16),
    ("Braided stair runner","rectory_linen",.14),
])
patch_glb(room/"iron_bed.glb", [
    ("Unbleached linen","rectory_linen",.19),
    ("Ticking","rectory_linen",.13),
    ("Madder brown checked wool","rectory_linen",.19),
])
patch_glb(room/"kitchen_workwall.glb", [
    ("Smoked scrubbed pine","rectory_wood",.23),
    ("Rubbing on dark stained pine","rectory_wood",.21),
    ("Flaking grey-green cabinet paint","rectory_wood",.16),
    ("Ticking","rectory_linen",.13),
    ("Ivory enamel backsplash","rectory_tile",.20),
], ("WashableBacksplash","Ivory enamel squares","Ivory enamel backsplash"))
# Keep the original draw meshes, transforms, vertex attributes and albedo.
props = project / "assets/world_rework_art/final_rooms"
for model,asset,label,depth,metal in PROP_MAPS:
    listing=json.loads((sources/f"{asset}.json").read_text())
    md=listing["arm"]["1k"]["jpg"]
    raw=(sources/f"{asset}_arm_1k.jpg").read_bytes()
    assert md5(raw).hexdigest()==md["md5"], asset
    pack_orm(label,raw,128,dict(license="CC0-1.0",asset=f"https://polyhaven.com/a/{asset}",url=md["url"],upstream_md5=md["md5"]),.88,.46,metal)
    patch_glb(props/(model+".glb"), [(asset,label,depth)], restored_orm=label)

for model,stem,material,depth in COR:
    f=sources/(stem+".glb")
    src,normal,orm=embedded_maps(f)
    info=dict(license="Cor-sys Licensing Agreement (project use only)",
              asset="https://cor-sys.itch.io/north-atlantic-winter",
              file=f.name, input_model_sha256=sha256(src).hexdigest())
    write(model,pixels(normal,256),dict(info,input_sha256=sha256(normal).hexdigest()))
    pack_orm(model,orm,128,info,.88,.42,0.11 if model in ("cabin_door","woodshed") else 0.0)
    patch_glb(props/(model+".glb"), [(material,model,depth)], restored_orm=model)

f=sources/"mitten.glb"
src,normal,orm=embedded_maps(f)
info=dict(license="CC0-1.0",asset="https://mint.gg/free-3d-models/knitted-winter-mitten",
          url="https://cdn.mint.gg/owned-artifacts/e8c87aa88bac778f0d0ef656d057ec8d338a6981481d5bb9d8d583d2e6bd7a5f",
          input_model_sha256=sha256(src).hexdigest())
write("mitten",pixels(normal,256),dict(info,input_sha256=sha256(normal).hexdigest()))
pack_orm("mitten",orm,128,info,.88,.34,0.0)
patch_glb(props/"mitten.glb", [("Material_0","mitten",.16)], restored_orm="mitten")
manifest_path.parent.mkdir(parents=True, exist_ok=True)
manifest_path.write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+"\n")
