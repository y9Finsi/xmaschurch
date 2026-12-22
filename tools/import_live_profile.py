"""Convert a Demon Lab v2 export to a reusable Godot motion profile."""
import json
from pathlib import Path
import sys

def convert(data):
    if data.get('format') != 'xmaschurch.demon-lab' or data.get('version') != 2:
        raise ValueError('Expected demon-lab v2')
    controls, effects = data['controls'], data['effects']
    def strength(key):
        effect = effects[key]
        return min(2, controls['power'] * effect['value']) if effect['enabled'] else 0
    values = dict(inertia=effects['chest']['value'] if effects['chest']['enabled'] else 0, line=strength('line'),
                  relief=strength('normals'), volume=controls['volume'], bounce=controls['bounce'], echo=strength('shadow'),
                  gaze=strength('gaze') * controls['tracking'] * data.get('world',{}).get('attention',True), hair=strength('hair'),
                  gesture=strength('gesture'), transition=strength('transition'),
                  blink_rate=controls['blinkRate'], tempo=controls['speed'], breathing=controls['breathing'],
                  parallax=controls['depth'] if effects['turn']['enabled'] else 0,
                  rim=strength('rim'), contact=strength('contact'),
                  highlights=strength('materials'), cel=strength('cel'), heat=strength('heat'), glow=strength('night'),
                  stillness=strength('freeze'), mood=strength('mood'), weight=strength('weight'),
                  approach=int(data.get('world',{}).get('reaction',True)),
                  curvature=int(data.get('world',{}).get('shape',True)))
    for key, val in values.items():
        if not 0 <= val <= 4:
            raise ValueError(key)
    world = data.get('world', {})
    fps = {'eco': 24, 'normal': 30, 'high': 60}[data.get('quality','normal')]
    return ('[gd_resource type="Resource" format=3]\n\n'
            '[ext_resource type="Script" path="res://addons/sprite_rig/live/profile.gd" id="1"]\n'
            '[ext_resource type="Resource" path="res://scenes/characters/demon_fields.res" id="2"]\n\n'
            '[resource]\nscript = ExtResource("1")\n'
            'layer_fields = ExtResource("2")\njoin_zone = Vector4(0.343,0.216,0.118,0.049)\njoin_pose = "demon_girl"\n'
            'head_pivot = Vector2(0.51,0.171)\n'
            'center = Vector2(0.477, 0.283)\nradius = Vector2(0.178, 0.073)\n'
            + ''.join(f'{key} = {min(2,val):.5f}\n' for key,val in values.items())
            + 'gaze_layer = "eyes"\nleft_eye = Vector2(0.427,0.1166)\nright_eye = Vector2(0.55,0.1085)\n'
            + f'paint_fps = {fps}\n'
            + f'feet = {str(bool(world.get("feet",True))).lower()}\n'
            + f'cadence = {round(12*effects["cadence"]["value"]) if effects["cadence"]["enabled"] else 0}\n'
            + f'follow = {str(bool(world.get("followBody",True))).lower()}\n'
            + f'lod = {str(bool(world.get("lod",True))).lower()}\n')

if __name__ == '__main__':
    Path(sys.argv[2]).write_text(convert(json.loads(Path(sys.argv[1]).read_text())))
