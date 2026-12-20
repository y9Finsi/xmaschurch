#!/usr/bin/env python3
"""Summarize night_art_inventory.gd JSONL without confusing headless records with visual QA."""
import csv
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

raw, dest = map(Path, sys.argv[1:3])
dest.mkdir(parents=True, exist_ok=True)
subjects = defaultdict(lambda: {"states": set(), "rooms": set(), "paths": set(), "issues": set(), "slots": set(), "textures": set()})
counts, light_rows, grade_rows, fog_rows = [], [], [], []

def save(name, header, rows):
    with (dest / name).open("w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t")
        w.writerow(header)
        w.writerows(rows)

def short(p):
    return p.replace("/root/NightArtInventory/","")

def room(p):
    p = short(p).split("/")
    if p[0] == "Мир":
        return " / ".join(p[1:3])
    return " / ".join(p[:2])

def val(r):
    return ",".join(map(str,r)) if isinstance(r,list) else r

def store(t, r):
    return [t] + [val(r[x]) for x in ('p','vis','class','xyz','aim','srgb','energy','range_m','cone_angle','shadow','volumetric_fog_energy','projector')]

for path in sorted(raw.glob("*.jsonl")):
    key=path.stem
    rows = [json.loads(l) for l in path.read_text().splitlines()]
    if not any(r['t']=='environment' for r in rows):
        continue
    bytype=defaultdict(list)
    for r in rows:
        bytype[r['t']].append(r)
    lights=bytype['light']
    states=bytype['environment'][0]
    for row in lights:
        light_rows.append(store(key,row))
    for row in bytype['grade']:
        grade_rows.append([key] + [row[x] for x in ('p','tonemapper','exposure','ambient_energy','ambient_color','fog','fog_density','fog_color','volumetric','volumetric_density','glow','glow_intensity','adjustment','lut','ssr')])
    for row in bytype['fog_volume']:
        fog_rows.append([key] + [val(row[x]) for x in ('p','vis','xyz','size','shape')])
    counts.append([key,states['scene'],states['day'],states['phase'],states['display'],sum(r['vis'] for r in lights),sum(r['vis'] and r['shadow'] for r in lights),len(lights),len(bytype['fog_volume']),len(bytype['mat']),len(bytype['texture']),len(bytype['instance']),sum(r['vis'] for r in bytype['instance'])])
    # Candidate snapshots validate registrations, not part of the baseline inventory.
    if key.startswith('candidate'):
        continue
    def index(kind):
        return {r['id']:r for r in bytype[kind]}
    mats,tex,mesh,bspec=index('mat'),index('texture'),index('mesh'),index('mat_spec')
    for row in bytype['instance']:
        if not row['vis']:
            continue
        for surf,mid in enumerate(row['mats']):
            if not mid or mid not in mats:
                continue
            m=mats[mid]
            b=bspec.get(mid,{})
            material=m['p'] if m['p'].startswith('res://') else (m.get('shader',m.get('name','')) or m['class'])
            bound={n:tex[v]['p'] for n,v in m['textures'].items() if v in tex}
            data = mesh[row['mesh']]['surfs'][surf]
            if m.get('unshaded') or m.get('transparency',0):
                continue
            flags=set()
            slots=set()
            if 'albedo_slot' in m:
                ac=str(m['albedo_slot']); nc=str(m['normal_slot']); rc=str(m['roughness_slot']); oc=str(m['ao_slot'])
                slots.add('standard')
                if not bound.get(ac):
                    flags.add('solid_or_vertex_color')
                if not m['normal'] or not bound.get(nc):
                    flags.add('no_bound_normal')
                if not bound.get(rc):
                    flags.add('constant_roughness')
                if not b.get('occlusion') or not bound.get(oc):
                    flags.add('no_occlusion_map')
                if m['normal'] and bound.get(nc) and not m['tri'] and (data['tg'] != data['v'] or data['uv'] != data['v'] or data['degenerate_uv'] > 0):
                    flags.add('uv_or_tangent_review')
            elif m['class']=='ShaderMaterial':
                normal=bool(m.get('normal_writes'))
                slots.add('shader_normal_output' if normal else 'shader_no_normal_output')
                if normal and not any(re.search(r'(relief|normal|bump)', u,re.I) for u in bound):
                    flags.add('procedural_or_unresolved_normal')
                if not bound:
                    flags.add('no_resolved_texture')
            else:
                continue
            if not flags:
                continue
            paths=subjects[(material,m.get('name',''),room(row['p']))]
            paths['paths'].add(short(row['p'])+f'[{surf}]')
            paths['states'].add(key)
            paths['issues'].update(flags)
            paths['slots'].update(slots)
            paths['textures'].update(bound.values())

save('state_summary.tsv',['state','scene','day','phase','backend','visible_lights','visible_shadow_lights','all_lights','fog_nodes','materials','textures','renderable_nodes_or_batches','visible_nodes_or_batches'],counts)
save('light_sources.tsv',['state','source_node','active','class','global_position','forward_axis','srgb','energy','range_m','cone_degrees','shadow','volume_energy','projector_resource'],light_rows)
save('camera_environment.tsv',['state','environment_node','tonemapper','exposure','ambient_energy','ambient_rgb','fog','fog_density','fog_rgb','volumetric','volumetric_density','glow','glow_intensity','adjustment','lut','ssr'],grade_rows)
save('fog_volumes.tsv',['state','node','shown','global_position','size','shape'],fog_rows)
save('material_flags.tsv',['material_or_shader','resource_name','zone','node_surface_count','example_surfaces','states','check_flags','binding_type','resolved_texture_paths'],[
    [mat,name,zone,len(group['paths']),'; '.join(sorted(group['paths'])[:8]),', '.join(sorted(group['states'])),', '.join(sorted(group['issues'])),', '.join(sorted(group['slots'])),', '.join(sorted(group['textures']))]
    for (mat,name,zone),group in sorted(subjects.items())
])
print(f"{len(counts)} states, {len(light_rows)} source-state rows, {len(fog_rows)} fog-state rows, {len(subjects)} material groups to triage (not equal to defects)")
