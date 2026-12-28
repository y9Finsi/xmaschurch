# Parish detail scans (24 December 2026)

- **Church Bricks 03**, Rob Tuytel: https://polyhaven.com/a/church_bricks_03
- **Monastery Stone Floor**, Amal Kumar: https://polyhaven.com/a/monastery_stone_floor
- Both are [CC0](https://polyhaven.com/license). Six public 1K JPG source images
  (Diffuse, nor_gl, arm for each set) were checked against the file checksums in
  the official per-asset Poly Haven API, not scraped from rendered previews.
- The pigments retain the scans' relative tone but are locally washed to match
  the existing neutral limestone/plaster palette; no baked lighting added.
  OpenGL normals are encoded as PNG. ARM is repacked at 512² (R=AO, G=roughness,
  B=0 dielectric); all six maps are derived from real source texture images.
- The stained-glass normal and ORM are existing project GothicLikeStructures
  resources, **not** Poly Haven material and not relicensed here.

## Timber and stained-glass second pass

- **Dark Wooden Planks**, Amal Kumar: https://polyhaven.com/a/dark_wooden_planks
- **Fine Grained Wood**, Rob Tuytel: https://polyhaven.com/a/fine_grained_wood
- Both CC0 (https://polyhaven.com/license). Matched 1K JPG diffuse, normalGL and
  ARM from the official per-asset API, each checked against its published MD5.
  Diffuse hue/gain normalized to the parish's dark brown finish. Oak is rotated
  a quarter turn for stock grain, including rotating the actual GL normal
  vectors with the pixels; its linear G roughness is included in alpha for the
  furniture shader and both materials retain packed 512² AO/roughness maps.
  No height-generated normal or generative asset used.
- **Laon Cathedral stained glass**, Szilas, CC0 1.0, 6 May 2007:
  https://commons.wikimedia.org/wiki/File:Stained-glass_window_in_Laon_cathedral_2007-05-06-02.jpg
  Original SHA-1 `612309121699cbaab6bdd062df51c0d9d9f68b3e` matches Commons.
- **Bristol Cathedral rose window**, Adrian Pingstone (Arpingstone), photograph
  April 2005, released by its author into the worldwide public domain:
  https://commons.wikimedia.org/wiki/File:Bristol.cathedral.rose.window.arp.jpg
  Original SHA-1 `ba8d2aad3e9351968e5b8a9a606324345944a3b5` matches Commons.
- Cropped glass-only regions, resize to 512×1024 / 1024², mild photographic tone
  adjustment, and derive alpha glass-vs-dark-lead coverage from the same
  source exposure. These are colour/transmission masks, **not** claimed as
  physically calibrated diffuse scans. Existing real Gothic normal/ORM remain;
  the shader's derivative relief now follows the actual photographic came.
  No generated pictures and no source cathedral wall geometry copied.

## Style correction (author feedback, 24 December)

The cathedral photograph atlases above are retained as source assets and comparison
only; they are **not bound** after the author rejected the realistic photo style.
The replacements `glass_parish_lancet.png` and `glass_parish_rose.png` are manually
specified geometric patterns/recolours of the resident Loafbrr glass art from
[the original Gothic-Like Structures pack](https://loafbrr.itch.io/gothic-like-structures),
whose publisher marks it CC0 1.0 and No Generative AI. The cropped alpha grid is
from `StainedGlass_A_GlassMask_1_1K.png`; colour variation from
`StainedGlass_A_Diffuse_1K_Blue_A.png`. The broad quiet amber/ruby/teal/cobalt fields,
quatrefoil medallions and twelve-petal rose have hand-defined geometric borders.
No external photograph or generated illustration is used in the active shader.
Original brick maps (`refboard_world/church_masonry_color.png` and original
Loafbrr `Wall_Brick_A_Normal_1K.png`/`Wall_Brick_A_ORM_1k.png`) are restored.
The Poly Haven Church Bricks 03 scan above is preserved as an unused asset.

## Door UV atlases

- Four original Door_A/B/C/D UV island maps by Loafbrr (same CC0 pack above).
- Actual new timber pigment derived from the previously documented Fine Grained
  Wood scan and registered OpenGL normal/roughness. Iron pigment and microrelief
  from the resident Poly Haven [Rusty Iron](https://polyhaven.com/a/rusty_iron)
  CC0 data (`finish_library/iron.png`, `final_world/rusty_iron_n.png`).
- Identical atlas island layout, recoloured with real stock and a distinct
  material-class alpha map; new `parish_door.gdshader` additionally retains
  original paired UV-space normal/ORM and object-local registered PBR grain.
  Active church placement uses source atlases A and D; B/C replacements are
  prepared for the kit. No changes to original imported vendor binaries.

## Final author revisions — geometric glass and portal lanterns

- `glass_parish_lancet_geometric.png` deliberately retains the original CC0 Loafbrr
  diamond grid with the flower medallions removed. Connected white glass cells of
  the existing mask are recoloured into strict blue/teal/ruby/amber diamonds and
  a simple border. Original `glass_parish_lancet.png` remains for comparison only.
  The active `glass_parish_rose.png` file is byte-identical to the prior version.
- Portal amber glass: [Lantern Chandelier 01](https://polyhaven.com/a/lantern_chandelier_01),
  Poly Haven CC0. Official 1K glass diffuse, OpenGL normal and ARM downloaded from
  the public API and individually verified with the provided MD5. Matching valid
  atlas patch cropped to 256², reflected to seamless 512² (GL normal components
  reflected consistently), pigment gently normalized for the existing warm amber
  material. Both UV-less bracket models use that actual glass grain with local
  triplanar UV, original emission kept. Forged metal uses the previously credited
  [Rusty Iron](https://polyhaven.com/a/rusty_iron); snow uses resident powder. The
  actual source lantern glass normal/roughness/AO are used; no generative asset.
- All temple-only wood surfaces see the existing Fine Grained Wood CC0 material
  family, with actual separate endgrain from `refboard_rebuild/timber_end_*` (see
  the original project's corresponding source record). The source artwork/cloth/
  brass and glass surface assignments are unchanged.
