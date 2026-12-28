#!/usr/bin/env python3
"""Re-cut the two approved 592x1032 Angelessa cels into articulated layers.

All input PNGs stay read-only. Neutral pose keeps the original composite exactly.
Joint underlap is limited to 6 px of opaque, already-occluded interior. Never
invent a new outside silhouette or use an AI repaint as a visible source.
"""
from pathlib import Path
import hashlib
import json
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / 'assets/textures/characters/angelessa'
RIG = ROOT / 'scenes/characters/angelessa'
SIZE = (592, 1032)
FEET = (380, 1016)


def rgba(path):
    im = Image.open(path).convert('RGBA')
    assert im.size == SIZE, (path, im.size)
    return im


def polygon(points):
    im = Image.new('1', SIZE)
    ImageDraw.Draw(im).polygon(points, fill=1)
    return np.asarray(im, dtype=bool)


def underlap(src, owner, front_owned, dist):
    """Borrow nearest same-part pigment only under already-opaque front ink."""
    has_source = owner & (src[..., 3] != 0)
    colors = src[..., :3].copy()
    old = has_source.copy()
    for _ in range(dist):
        fresh = old.copy()
        for dy, dx in ((0, -1), (0, 1), (-1, 0), (1, 0), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            adj = np.roll(old, (dy, dx), (0, 1))
            if dy: adj[0 if dy > 0 else -1, :] = False
            if dx: adj[:, 0 if dx > 0 else -1] = False
            came_from = adj & ~fresh & front_owned & (src[..., 3] == 255)
            colors[came_from] = np.roll(colors, (dy, dx), (0, 1))[came_from]
            fresh[came_from] = True
        old = fresh
    a = np.where(owner, src[..., 3], (old & ~owner) * 255).astype(np.uint8)
    colors[a == 0] = 0
    return Image.fromarray(np.dstack((colors, a)))


def parts(im, keys, masks, pad=6):
    arr = np.asarray(im)
    owner = np.zeros(arr.shape[:2], dtype=np.uint8)
    for i, mask in enumerate(masks, 1):
        owner[mask] = i
    out = {k: underlap(arr, owner == i, owner > i, pad) for i, k in enumerate(keys)}
    parity = Image.new('RGBA', SIZE)
    for v in out.values():
        parity.alpha_composite(v)
    # Ignore RGB of fully transparent pixels: PNG encoders need not preserve it.
    before, after = map(np.asarray, (im, parity))
    assert np.array_equal(before[before[..., 3] > 0], after[before[..., 3] > 0])
    assert np.array_equal(before[..., 3], after[..., 3])
    return out


def write_rig(path, rig_id, display, layers, root, normal):
    header = path.read_text().splitlines()[0] if path.exists() else '[gd_resource type="Resource" script_class="SpriteRigDef" format=3]'
    s = [header,
        '[ext_resource type="Script" uid="uid://ceqbwdose1fxr" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]',
        '[ext_resource type="Script" uid="uid://cpxd56barirma" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]']
    for z, (key, parent, pivot, part) in enumerate(layers):
        arr = np.asarray(part)
        assert np.any(arr[..., 3] > 30), (rig_id, key)
        filename = root / f'{key}.png'
        part.save(filename, optimize=True)
        s.append('\n'.join((
            f'[sub_resource type="Resource" id="{key}"]',
            'script = ExtResource("2")',
            f'key = "{key}"',
            f'parent = "{parent}"',
            f'pivot = Vector2({pivot[0]}, {pivot[1]})',
            f'z_index = {z}',
            f'texture_path = "res://{filename.relative_to(ROOT).as_posix()}"',
        )))
    refs = ', '.join(f'SubResource("{r[0]}")' for r in layers)
    s.append('\n'.join(('[resource]', 'script = ExtResource("1")', f'id = "{rig_id}"',
        f'display_name = "{display}"', 'canvas_size = Vector2i(592, 1032)',
        'feet_pivot = Vector2(380, 1016)', 'ground_pivot = Vector2(380, 1016)',
        f'layers = Array[ExtResource("2")]([{refs}])', f'composite_normal = "{normal}"', '')))
    path.write_text('\n\n'.join(s), encoding='utf-8')


def build():
    source_paths = [
        ASSET / n for n in ('legs.png','torso_exact.png','neckline.png','wing_l.png','wing_r.png',
        'pose2/core.png','pose2/wing_l.png','pose2/wing_r.png')
    ]
    hashes = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in source_paths}
    reports = {}
    for opening in (False, True):
        pose = 'opening' if opening else 'cheek'
        folder = ASSET / 'sliced' / pose
        folder.mkdir(parents=True, exist_ok=True)
        opts = ASSET / 'pose2' if opening else ASSET
        if opening:
            body0 = rgba(opts / 'core.png')
            segments = parts(body0, ['torso','legs','foot','lap','arm_right','arm_left','hair_back','head'], [
                polygon([(0,504),(231,477),(332,468),(398,494),(470,595),(550,1031),(0,1031)]),
                polygon([(88,900),(77,791),(146,758),(184,739),(216,756),(239,781),(238,831),(197,902),(125,927)]),
                polygon([(0,510),(160,492),(226,456),(281,446),(337,451),(383,472),(425,459),(483,565),(447,680),(400,779),(357,901),(326,876),(303,833),(274,821),(254,784),(229,766),(197,760),(147,751),(77,757),(0,743)]),
                polygon([(407,233),(446,235),(463,302),(456,394),(442,448),(426,483),(389,475),(339,441),(352,413),(372,405),(400,377),(407,318),(411,270)]),
                polygon([(170,251),(212,241),(229,273),(232,318),(231,356),(229,398),(268,403),(283,382),(304,381),(335,400),(363,429),(358,462),(330,472),(280,462),(241,461),(217,479),(181,494),(166,466),(176,401),(171,341)]),
                polygon([(222,165),(239,195),(242,221),(222,244),(201,244),(185,266),(174,317),(176,386),(170,454),(167,481),(223,513),(209,548),(71,552),(62,289),(140,206)]),
                polygon([(216,205),(210,102),(237,19),(283,8),(373,9),(442,51),(453,113),(439,158),(426,201),(406,242),(383,243),(348,231),(339,206),(316,214),(289,214),(276,202),(253,204),(233,217),(211,227)]),
            ])
            pieces = [('wing_l','torso',(224,212),rgba(opts/'wing_l.png')),
                      ('wing_r','torso',(456,212),rgba(opts/'wing_r.png')),
                      ('torso','legs',(320,409),segments['torso']),
                      ('legs','',FEET,segments['legs']), ('foot','legs',(191,777),segments['foot']),
                      ('lap','legs',(324,491),segments['lap']),
                      ('arm_right','torso',(418,256),segments['arm_right']),
                      ('arm_left','torso',(198,257),segments['arm_left']),
                      ('hair_back','torso',(225,224),segments['hair_back']),
                      ('head','torso',(319,210),segments['head'])]
            normal = 'res://assets/textures/characters/angelessa/pose2/relief_n.png'
            old_stack = [rgba(opts/'wing_l.png'),rgba(opts/'wing_r.png'),body0]
            filename = 'angelessa_pose2.rig.tres'
            rig_id, title = 'angelessa_opening_seated','Ангелесса — руки на колене'
        else:
            body0 = rgba(opts / 'torso_exact.png')
            base_legs = rgba(opts / 'legs.png')
            legparts = parts(base_legs, ['legs','foot'], [
                polygon([(0,710),(102,704),(142,709),(170,740),(185,769),(177,960),(0,962)])
            ])
            segments = parts(body0, ['torso','lap','arm_right','arm_left','hair_back','head'], [
                polygon([(0,626),(100,605),(165,557),(210,489),(220,452),(225,424),(247,412),(268,403),(299,404),(332,418),(358,437),(394,456),(421,459),(464,488),(520,529),(568,1031),(0,1031)]),
                polygon([(416,210),(473,250),(482,286),(463,367),(445,427),(422,465),(395,467),(360,454),(336,426),(335,400),(364,398),(384,394),(397,369),(405,327),(403,282)]),
                polygon([(208,208),(232,194),(258,212),(283,244),(305,249),(337,267),(326,282),(336,314),(330,351),(314,376),(304,407),(272,407),(246,414),(224,434),(217,403),(218,378),(228,354),(233,330),(219,296),(197,263),(193,245)]),
                polygon([(195,169),(221,188),(229,199),(215,222),(199,239),(190,260),(196,281),(212,320),(222,349),(227,392),(218,451),(193,515),(145,598),(132,620),(49,604),(63,391),(115,244)]),
                polygon([(169,115),(202,61),(232,27),(269,13),(328,8),(389,21),(457,90),(466,128),(456,169),(425,202),(408,222),(394,264),(380,330),(369,350),(356,319),(343,282),(344,257),(326,245),(310,240),(282,231),(265,214),(238,224),(224,213),(231,190),(203,198),(190,174)]),
            ])
            pieces = [('wing_l','torso',(240,200),rgba(opts/'wing_l.png')),
                      ('wing_r','torso',(402,195),rgba(opts/'wing_r.png')),
                      ('legs','',FEET,legparts['legs']), ('foot','legs',(141,725),legparts['foot']),
                      ('torso','legs',(361.5,464.5),segments['torso']),
                      ('lap','legs',(340,497),segments['lap']),
                      ('arm_right','torso',(418,246),segments['arm_right']),
                      ('arm_left','torso',(216,254),segments['arm_left']),
                      ('hair_back','torso',(199,223),segments['hair_back']),
                      ('head','torso',(318,253),segments['head']),
                      ('neckline','torso',(334,284),rgba(opts/'neckline.png'))]
            normal = 'res://assets/textures/characters/angelessa/angelessa_relief_n.png'
            old_stack = [rgba(opts/'wing_l.png'),rgba(opts/'wing_r.png'),base_legs,body0,rgba(opts/'neckline.png')]
            filename = 'angelessa.rig.tres'
            rig_id, title = 'angelessa_seated','Ангелесса (сидя)'

        before, after = Image.new('RGBA', SIZE), Image.new('RGBA', SIZE)
        for im in old_stack: before.alpha_composite(im)
        for _, _, _, im in pieces: after.alpha_composite(im)
        a,b = map(np.asarray,(before,after))
        differs = np.any(a!=b,axis=2)
        assert not np.any(differs), (pose, int(differs.sum()))
        write_rig(RIG / filename, rig_id, title, pieces, folder, normal)
        # Old Angelessa masks were RGB-only; their opaque alpha is not a
        # material channel. Map alpha to hair for the shared finish convention.
        from pack_character_rig import write_import_preset
        mask_path=opts/('surface_masks.png' if opening else 'angelessa_surface_masks.png')
        base_mask=Image.open(mask_path).convert('RGB')
        c=a[..., :3].astype(np.int16)
        # Restrict blonde strands to the actual authored head/hair ownership.
        head=np.maximum(np.asarray(segments['hair_back'])[...,3],np.asarray(segments['head'])[...,3])
        blonde=(c[...,0]-c[...,2]>18)&(c[...,1]-c[...,2]>11)&(c[...,0]>=c[...,1])&(c[...,1]>95)
        mat=np.asarray(base_mask)
        hair=Image.fromarray(np.where(blonde,head,0).astype(np.uint8)).resize(base_mask.size,Image.Resampling.BOX)
        result=Image.fromarray(np.dstack((mat,np.asarray(hair))))
        mask_target=folder/'materials_rgba.png'
        result.save(mask_target,optimize=True)
        write_import_preset(mask_target,0,0,False,True)
        reports[pose] = {'layers': [key for key,*_ in pieces], 'canvas': list(SIZE),
            'visible_pixels': int((a[...,3]>0).sum()), 'changed_rgba_pixels': int(differs.sum()),
            'feet_pivot': list(FEET), 'neutral_rgba_sha256': hashlib.sha256(a.tobytes()).hexdigest()}
    for p,h in hashes.items(): assert hashlib.sha256((ROOT/p).read_bytes()).hexdigest() == h
    (ASSET / 'sliced' / 'seated_parity.json').write_text(json.dumps({'poses':reports,'source_files_sha256':hashes}, indent=2)+'\n')
    print(json.dumps(reports, indent=2))


if __name__ == '__main__':
    build()
