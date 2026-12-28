# Parish cast: layered closeups, cheap distance

The existing parish cards still own gameplay transforms, placement, dialogue
cues, seated crops and the rear drawings. The seven `ParishDrawing` roles add a
registered `SpriteRig3D` for the nearest actor in the active camera frustum
(enter 6 m, exit 6.7 m), including rear, walking, seated and asymmetrical poses. A camera may activate only one
paired render target at once; leaving the close shot frees both targets. A
painted quad remains visible during the first three frames of rig warmup. The
rear/walking modes have their own painted layers, independent animated
normal fields and neutral rear eyes; seats preserve the actual pew crop
and height, while the Silent visitor has its own asymmetric pose.
Distant actors remain one quad. No Snow Road mourners instantiate this
adapter. The Day 4 original spectral spirit and its flipped variant use
the same close-only strategy on their own exact silhouette and tint.

## Building the assets

1. From the project root, run `python3 tools/build_parish_rigs.py
   --input-dir ~/Downloads`. It registers the supplied RGBA slices of six
   parish designs to the original author canvas, with neutral pixels restored
   exactly. Hidden overlap uses only the supplied inpainting. The seventh pose
   (`young_stand`) uses the original in-game artwork and its author layers.
   The unsuffixed `03ae8c9a279d8820` is the girl-with-scarf trousers, not the
   father's art.
2. Run the shared packer on the seven `assets/characters/parish_rigs/<pose>/<pose>.rig.tres`
   resources with `--out assets/characters/parish_rigs/packed
   --fields-out assets/characters/parish_rigs/parish_fields.res`. Keep small
   eye/glint layers lossless. The full-canvas authored extracts and crops are
   technical outputs, never replacements for the authored source textures.
3. Build the ReliefLibrary with `godot --headless --path . --script
   tools/build_relief_library.gd --
   res://assets/characters/parish_rigs/packed/manifest.json`, then import the
   new textures in Godot. Surface mask PNGs are data, not alpha-bleed images.
   All rigs draw through the common finish + synchronized moving normals.

The 43 input slices align at 99.35–99.84% silhouette IoU before restoring
original alpha. `registration.json` records per-layer coverage and padding.
All seven neutral uncompressed reconstructions reproduce 100% of visible
author RGBA, including partial alpha at the silhouette. The boy has no gaze
shader or camera-controlled eyes in either rendering mode.

## Tests

With isolated HOME and a pinned localhost Runtime MCP endpoint, load
`res://tools/qa_parish_rigs.tscn -- <isolated-home>`. The seven roles are staged
through the actual main church lectern (`main.tscn`), not copies in a studio.
It checks visible pose, skin/cloth material map, synchronized relief, world
size/feet, real MCP node state, authored expression interpolation, far/rear
fallback, the one-pair budget, seated crop and jump-scare variant.
The first complete headless run passed **77/77**; the four existing Day 1
story smoke branches also reported zero assertion failures.

Native Metal QA of the integrated build also passed the shared parish phase
(**83/83**), with all seven actors visually inspected in the main church,
including neutral boy eyes, the elder's cane and full-length feet. This was
not a Windows/Android or sustained-traffic benchmark. The simulated
worst-case transforms beyond the screenshot poses can expose tiny gaps
between folded sleeves; the inspected gameplay fronts had no visible
continuous split, so no unverified tuning was applied after those captures.

## Unified 1.44 and variants

The seven front roles now use relief / rim / highlights = 1.44 with
moving normal fields, material masks and edge-only live line (close .88;
far .34–.88 without attenuating the 1.44 lighting gains). Their story
expressions remain the high-resolution registered front art, with
responding head/body/arms rather than substituting the 64×96 historical
placeholder cels. The uniquely authored Silent horror cel remains its
actual lower-resolution source; there is no replacement high-resolution
painting to invent here.

Build seven rear views, Silent distortion and two spirit variants via
`python3 tools/build_parish_variants.py`. Rear cuts and ghost cuts use
only existing source pigment; hidden seams use small concealed overlaps,
not generated missing anatomy. The 61 alternate layer relief fields are
indexed in `variants/variant_fields.res`. To regenerate the fields use
the shared packer with all ten variant rigs then
`godot --headless --path . --script tools/build_relief_library.gd --
res://assets/characters/parish_rigs/variants/packed/manifest.json`.
Both front and rear boy retain permanently neutral eyes.

After the unified 1.44 and all alternate-pose pass, the updated real
main-church Runtime MCP test passed **109/109** (exit 0; no parse, shader
or import error in the run). It now checks every front / rear pairing,
walking, exact near and one-quad finish settings, distinct masked
distortion, seated crop, near-pair budget, three Day 4 spirit hosts,
mirror-specific rig, fade and distant release. Four ObjectDB cleanup
instances were reported at exit. New variant source/normal sheets were
also inspected visually; the integrated Metal showcase is separate QA.
