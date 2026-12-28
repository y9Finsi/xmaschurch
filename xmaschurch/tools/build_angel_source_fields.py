from pathlib import Path
import numpy as np,re,json,sys,argparse
from PIL import Image
R=Path(__file__).resolve().parents[1];ap=argparse.ArgumentParser();ap.add_argument('--run',type=Path,required=True);T=ap.parse_args().run
sys.path.insert(0,str(R/'tools'));from pack_character_rig import build_sdf_field
for label,poses in [('angel',['provided','crossed','thinking','hair_touch']),('angelessa',['opening','cheek'])]:
 fields={}
 for p in poses:
  d=T/'stage'/p;reg=json.loads((d/'registration.json').read_text());tr=next(d.glob('*.tres')).read_text()
  for block in tr.split('[sub_resource'):
   if 'key = ' not in block:continue
   k=re.search(r'key = "([^"]+)"',block)[1]
   if k=='mouth':continue
   m=re.search(r'^texture_path = "([^"]+)"',block,re.M)
   path=m[1];r=reg['layers'][k];out=T/'fields'/f'{p}-{k}.png'
   build_sdf_field(np.array(Image.open(d/(k+'.png')).getchannel('A')),out)
   fields[path]={'field_path':str(out),'bounds':r['offset']+r['size']}
 manifest={'fields':fields,'fields_out':str(T/'packed'/f'{label}_source_fields.res')}
 (T/f'{label}-fields.json').write_text(json.dumps(manifest,indent=2))
 print(label,len(fields))
