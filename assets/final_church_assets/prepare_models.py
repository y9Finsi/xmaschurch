"""Prepare locally downloaded originals for Godot 4.8 (see SOURCES.md).
Usage: python3 prepare_models.py /path/to/downloads
Downloads are recorded in SOURCES.md; this tool doesn't access the network.
"""
import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent
FORMATS = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
DIM = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
NORMAL = {5120: 127.0, 5121: 255.0, 5122: 32767.0, 5123: 65535.0, 5125: 4294967295.0}


def open_glb(path):
    raw = path.read_bytes()
    _, version, size = struct.unpack_from("<4sII", raw)
    assert raw[:4] == b"glTF" and version == 2 and size == len(raw)
    n = struct.unpack_from("<I", raw, 12)[0]
    return json.loads(raw[20 : 20 + n]), bytearray(raw[28 + n :])


def append_view(data, blob, payload, target=None):
    blob += b"\0" * (-len(blob) % 4)
    view = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(payload)}
    if target:
        view["target"] = target
    data["bufferViews"].append(view)
    blob += payload
    return len(data["bufferViews"]) - 1


def unpack(data, blob, index):
    acc = data["accessors"][index]
    view = data["bufferViews"][acc["bufferView"]]
    typ = acc["componentType"]
    fmt = "<" + FORMATS[typ] * DIM[acc["type"]]
    stride = view.get("byteStride", struct.calcsize(fmt))
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    values = [struct.unpack_from(fmt, blob, start + stride * i) for i in range(acc["count"])]
    if acc.get("normalized"):
        values = [tuple(max(-1.0, x / NORMAL[typ]) for x in v) for v in values]
    return values


def replace_accessor(data, blob, index, items, component, target):
    acc = data["accessors"][index]
    arity = DIM[acc["type"]]
    packed = b"".join(struct.pack("<" + FORMATS[component] * arity, *row) for row in items)
    acc["bufferView"] = append_view(data, blob, packed, target)
    acc["componentType"] = component
    acc["count"] = len(items)
    acc.pop("byteOffset", None)
    acc.pop("normalized", None)
    if "min" in acc:
        acc["min"] = [min(row[c] for row in items) for c in range(arity)]
    if "max" in acc:
        acc["max"] = [max(row[c] for row in items) for c in range(arity)]


def decode(data, blob, texture_size=512):
    for mesh in data["meshes"]:
        for prim in mesh["primitives"]:
            if "indices" not in prim:
                n = data["accessors"][prim["attributes"]["POSITION"]]["count"]
                prim["indices"] = len(data["accessors"])
                data["accessors"].append({"type": "SCALAR"})
                replace_accessor(data, blob, prim["indices"], [(i,) for i in range(n)], 5123 if n < 65536 else 5125, 34963)
            for index in prim["attributes"].values():
                if data["accessors"][index]["componentType"] != 5126:
                    replace_accessor(data, blob, index, unpack(data, blob, index), 5126, 34962)
    for tex in data.get("textures", []):
        ext = tex.get("extensions", {})
        if "EXT_texture_webp" in ext:
            tex["source"] = ext.pop("EXT_texture_webp")["source"]
        if not ext:
            tex.pop("extensions", None)
    for image in data.get("images", []):
        view = data["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        pic = Image.open(io.BytesIO(blob[start : start + view["byteLength"]]))
        if image["mimeType"] == "image/webp" or max(pic.size) > texture_size:
            pic.thumbnail((texture_size, texture_size), Image.Resampling.LANCZOS)
            with io.BytesIO() as stream:
                pic.save(stream, format="PNG", optimize=True)
                image["bufferView"] = append_view(data, blob, stream.getvalue())
            image["mimeType"] = "image/png"
    for key in ("extensionsUsed", "extensionsRequired"):
        data[key] = [e for e in data.get(key, []) if e not in {"KHR_mesh_quantization", "EXT_texture_webp"}]
        if not data[key]:
            data.pop(key)


def keep_faces(data, blob, node_index, predicate):
    node = data["nodes"][node_index]
    meshes = data["meshes"][node["mesh"]]["primitives"]
    for prim in meshes:
        verts = unpack(data, blob, prim["attributes"]["POSITION"])
        indices = [i[0] for i in unpack(data, blob, prim["indices"])]
        t, s = node.get("translation", [0, 0, 0]), node.get("scale", [1, 1, 1])
        kept = []
        for i in range(0, len(indices), 3):
            tri = indices[i : i + 3]
            xyz = [sum(verts[v][a] for v in tri) * s[a] / 3 + t[a] for a in range(3)]
            if predicate(*xyz):
                kept.extend((j,) for j in tri)
        if kept:
            typ = data["accessors"][prim["indices"]]["componentType"]
            replace_accessor(data, blob, prim["indices"], kept, typ, 34963)
        else:
            node.pop("mesh")


def save(data, blob, target):
    # Trim obsolete source buffers instead of shipping the superseded chunks.
    views = set(a["bufferView"] for a in data["accessors"])
    views.update(i["bufferView"] for i in data.get("images", []))
    fresh = bytearray()
    for i, view in enumerate(data["bufferViews"]):
        if i not in views:
            view.update(byteOffset=0, byteLength=4)
            continue
        start = view.get("byteOffset", 0)
        fresh += b"\0" * (-len(fresh) % 4)
        view["byteOffset"] = len(fresh)
        fresh += blob[start : start + view["byteLength"]]
    fresh += b"\0" * (-len(fresh) % 4)
    data["buffers"][0]["byteLength"] = len(fresh)
    header = json.dumps(data, separators=(",", ":"), ensure_ascii=True).encode("ascii")
    header += b" " * (-len(header) % 4)
    target.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(fresh))
                       + struct.pack("<I4s", len(header), b"JSON") + header
                       + struct.pack("<I4s", len(fresh), b"BIN\0") + fresh)


def build(root):
    assets = {
        "altar.glb": "cathedral_stone_altar_source.glb",
        "chandelier.glb": "iron_chandelier.glb",
        "frame.glb": "wall_artwork_panel.glb",
        "angel_mint.glb": "stone_garden_angel.glb",
        "cross_mint.glb": "wooden_wall_cross.glb",
        "bench.glb": "refectory_bench.glb",
        "votive_table.glb": "monastery_votive_table.glb",
        "candle_stand.glb": "monastery_candle_stand.glb",
        "bracket_lantern.glb": "snow_bracket_lantern.glb",
        "east_lantern.glb": "forged_wall_lantern.glb",
        "handbell.glb": "bronze_handbell.glb",
        "conf_stool.glb": "confession_oak_stool.glb",
    }
    for src, dest in assets.items():
        if not (root / src).exists():
            continue
        data, blob = open_glb(root / src)
        decode(data, blob, 512 if src == "angel_mint.glb" else 256)
        if src == "altar.glb":
            # The stand-alone centre ornament is replaced by the angel and its cross.
            # Keep the source stone, red runner, and the two unlit candlesticks.
            for i, n in enumerate(data["nodes"]):
                if n.get("name") in {"cathedral-altar_2", "cathedral-altar_3"}:
                    keep_faces(data, blob, i, lambda x, y, z: abs(x) > 0.42)
                if n.get("name") == "cathedral-altar_4":
                    n.pop("mesh")
        if src == "chandelier.glb":
            # Separate the upper gold flames so the existing Day 0 candle reveal
            # still turns the exact original circuit on and off.
            for i, n in enumerate(list(data["nodes"])):
                if n.get("name") == "iron-chandelier_2":
                    import copy
                    clone = copy.deepcopy(n)
                    clone["name"] = "CandleFlames"
                    m = copy.deepcopy(data["meshes"][n["mesh"]])
                    for prim in m["primitives"]:
                        data["accessors"].append(copy.deepcopy(data["accessors"][prim["indices"]]))
                        prim["indices"] = len(data["accessors"]) - 1
                    data["meshes"].append(m)
                    clone["mesh"] = len(data["meshes"]) - 1
                    data["nodes"].append(clone)
                    for parent in data["nodes"]:
                        if i in parent.get("children", []):
                            parent["children"].append(len(data["nodes"]) - 1)
                    for scene in data["scenes"]:
                        if i in scene.get("nodes", []):
                            scene["nodes"].append(len(data["nodes"]) - 1)
                    keep_faces(data, blob, i, lambda x, y, z: y <= 0.77)
                    keep_faces(data, blob, len(data["nodes"]) - 1, lambda x, y, z: y > 0.77)
        save(data, blob, ROOT / dest)
        print(src, "->", dest)


if __name__ == "__main__":
    build(Path(sys.argv[1]))

