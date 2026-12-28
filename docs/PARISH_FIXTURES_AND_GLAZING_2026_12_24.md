# Parish fixtures, timber, darker limestone and historical glazing

## Implementation

- 14 collision-preserving wood sections (two floors, two ceilings, six EastWing
  plank dividers, and four window head/sill/jamb pieces). Physically sized
  material projections continue across every split wall and distinguish grain
  directions. New 1K photographic timber/normal and 512² ARM maps; used on the
  eight nave pews (author-painted atlas retained as the dominant context), one
  refectory bench, organ and local lectern. Existing dream wood material is not
  edited and other shared wood-finish instances keep the old default.
- Main entrance fence gets the two imported cast-iron gate leaves with a
  compatible dark PBR finish and the front perimeter uses more of the existing
  decorative arch sections. Rear gameplay gate/bolt, original colliders,
  hinge animation pivots and repair actions remain. A true imported side lamp
  replaces its simplified former mesh; the front bracket fixtures are aligned
  to their existing spot/omni sources without retuning any lights.
- New full-colour source textures on historical stained glass, not a strip of
  noise or only a bump change: cropped Laon nave and Bristol rose photographs,
  geometry-derived mapping for narrow and wide apertures, and photo-derived
  lead opacity and relief. Existing actor crop, transparent optics, phase tint,
  radiance, material references and stone tracery stay in place.
- Church bricks and infill reflect 0.68/0.70/0.74 of the prior linear pigment;
  preserve slight cool bias and brighter carved trim without darkening whole
  scene. The flagstone pigment and lights/tonemapper stay unchanged.

Sources: [new timber/glazing maps](../assets/textures/parish_detail_2026/SOURCES.md)
 and [CC0 model packages](../assets/models/parish_fixture_2026/SOURCES.md).

## Verification

Godot Runtime MCP and the real headless Low `main.tscn` were used. A fresh
intermediate fixture pass scored 52/52: 14 wood sections, 8 nave pews, 1
refectory bench, 31 organ instances, side sconce PBR and both front gate leaves,
rear bolt/barriers, exact fit width and Runtime MCP live model query. Final
combined verification uses `tools/parish_fixture_probe.gd` and is recorded
below once the process exits. No GPU/Metal visual/FPS acceptance because the
shared no-focus guard remains unavailable. No project copies or commits.

Final combined 61/61 assertions passed, 32/32 actual glass surfaces had
valid fitted photograph frames, both images loaded at requested resolutions,
West story atlas was intact, and wall-only pigment parameters matched while
flagstone was unchanged. During the subsequent return-to-menu step, Godot
reported a concurrent kitchen-routine resource/scene parse problem
(`res://scenes/living_wing/kitchen_routine.tscn` in `main.tscn:126`).
The church assertions occurred before it; cross-team post-freeze smoke should
revalidate full main/menu transitions. The fixture/glazing shader uniform lists
and editor MCP resource loads succeeded. Headless shutdown warnings are not
GPU evidence.

## Final author-directed style correction and doors

- The photographic glazing was rejected. Its source asset files remain, but the
  active shader now binds newly restyled existing CC0 Loafbrr diamond-glass/palette
  patterns, geometric quatrefoils and rose; no historical photos are sampled.
  Fitted image charts stay per mesh: 512×1024 lancets and 768² rose. CPU material
  sampling at equal phase tint/radiance measured mean effective transmitting mask
  70.8→80.0% (lancet), 50.1→85.7% (rose, circular aperture). Absolute near-opaque
  area declined 22.4→15.8% and 47.4→10.3%. Linear mean estimated night-emission
  luminance .0395→.0574 and .0654→.0864, respectively. These are sample estimates,
  not GPU lighting observations. Same red phase and unchanged actual light settings.
- Restored the original pre–Church Bricks 03 wall colour, Loafbrr normal and ORM
  maps; old modular UV density was 6 m per tile, now continuous across the infill.
  Local pigment gain .72/.74/.78; no update to flagstone. Previously downloaded
  maps retained, not used by the two active masonry resources.
- All five temple door frames and seven movable leaves bind the new local shader
  and rebuilt A/D UV atlases with real wood/iron. Door B's two leaves actually use
  Door_A atlas in the source kit; main portal uses Door_D. Remaining two B/C
  atlases are ready but have no active placed leaves. Existing handle geometry,
  hinge pivots, state, locked behaviour and colliders preserved, as are bath/store
  shader paths. Sample sheet compares all four authored UV maps and replacements.
- Reference entrance posts and arches already shared `trim.tres`. Twelve clustered
  shaft bodies and eight capitals/lips in procedurally generated Stonework used
  unrelated procedural mineral. Only those segments were moved to this exact
  trim material; generated UV follows the entrance post's 6m U and V strip
  .0015–.3735 (measured .0626–.3438), tangents generated. Surrounding decorative
  bronze, forged metal, snow and other material slots remain unchanged.
- Final headless Low run 123/123 using the actual world and authenticated MCP:
  all 32 fitted glazing surfaces, old wall colour/normal/ORM restored, exact
  original scale, 5 frames+7 doors with colliders and open→restore pivots, all
  active doors read through runtime MCP, reference columns/arches and generated
  column UV/tangents. Exit 0; no parse/resource/shader errors, only six ObjectDB
  warnings at shutdown. GPU no-focus guard remains unavailable and no native
  GPU render/fps/screenshots claimed. No global lighting, geometry or gameplay
  changes in this material correction.

## Author revisions at 01:57–02:02

- Ordinary lancets have no flower medallions; strict blue/teal/ruby/amber
  diamonds recolour the existing CC0 source mask. Existing rose atlas SHA-256
  unchanged. 32/32 fitted active glass surfaces, 29 same dressed-stone modular
  frames; 4 side-window frame/crossbar sets now share that reference trim,
  both 24 vertices each on the new material. No dimensions/geometry changed.
- Original brick gain .72/.74/.78 → .66/.68/.72 (sample linear Y .327→.301),
  normal .34→.47, real AO .54→.68, recessed joint pigment .055→.085. Modest
  material-local two-neighbour microcontrast .24 only within 4.5–13m smooth
  range, no global camera sharpen. Original aligned 6m chart and flags intact.
  Fresh headless Low / Runtime MCP: 59/59. Exit warning: dummy renderer RID
  (1 allocation) and 6 ObjectDB instances, not native GPU evidence.
- Exterior inventory before/after: 48 modular masonry + 37 infill surfaces
  already paired on the same registered masonry family; no vendor brick
  material remained on that structural shell. Outside world-dressing had four
  distinct ashlar buttresses, six broad slate bases/courses and eight + eight
  small procedural repair marks. All 26 now use the identical active masonry
  material and continuous world chart. The existing 8 solid colliders, 8 snow
  boxes + 4 snow drifts, 6 iron elements, real trim/columns, roofs and decor
  were kept. Actual pre/post world inventory attained via Runtime MCP process.
- Both front portal lamp models carry distinct iron/glass/snow PBR finishes;
  all 6 active material slots bind colour/normal/roughness, physically fit by
  local triplanar sampling (source GLB lacks mesh UV). Original amber emission
  color and energy verified equal to source, actual lights unmodified.
- Clock 2, coat stand 1, confession chair 3, lectern+bell 17, side refectory 1,
  nave pews 8, four art-frame surfaces, four crosses, 122 organ instances (91
  moulding/edge parts), and seven roof longitudinal stock groups share the
  authentic Fine Grained Wood family. Seven distinct actual endcut groups
  preserved. Brass/clock glass, chair fabric, pictures and icons protected.
  Runtime Low / MCP `tools/parish_stock_probe.gd`: 34/34, no script/resource
  errors; six ObjectDB instances at shutdown. `tools/parish_glazing_polish_probe.gd`
  is the focused 59/59 window verification.
- A single explicitly authorized new attempt with the existing no-focus Metal
  guard ended before Godot launch (`UNAVAILABLE foreground or Quartz window owner
  metadata`; `game.done=not-started`). No bypass or repeat. Native GPU rendered
  visual/FPS acceptance remains outstanding, and comparison files are labelled
  texture/material samples and CPU data, not game screenshots.

## Author revision at 02:13 — darker, more volumetric original brick

- Only `masonry.tres` and `brick_infill.tres`: local linear pigment gain
  `.66/.68/.72` → `.52/.54/.58` (mean pigment linear Y `.301` → `.239`,
  ~20.7% lower), true normal relief `.47` → `.62`, texture AO `.68` → `.80`,
  local mortar recess `.085` → `.12`, near-only microscopic contrast `.24` → `.32`.
  Both wall materials remain aligned at the same 6m metric chart, on the
  original author pigment and existing matching normal and AO/roughness maps.
  Global shader, flags, trim/columns, glazing and lighting unchanged.
- Labelled CPU material A/B under identical chart and illustrative light:
  `10 Parish brick darker and deeper.jpg`. Normal response standard deviation
  under that illustrative light `.055` → `.071` (+28.7%); not a game screenshot.
- Updated `tools/parish_glazing_polish_probe.gd`: live authenticated Runtime MCP,
  actual main scene Low profile, 65/65 passed (48 modular walls, 37 infills,
  26 outer wall dressing pieces, same 32 fitted windows). No script or load
  failures. Previous baseline shutdown-only 6 ObjectDB and 1 dummy renderer
  RID warnings remain. SHA-256 verified unchanged floor, trim, shared shader
  and chapel glass. No native GPU attempt or visual claim (previous guard
  refused before launch), no global changes.
