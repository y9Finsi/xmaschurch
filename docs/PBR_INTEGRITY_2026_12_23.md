# Integrity of the PBR pipeline · 23 December

This is the third pass after [winter exteriors](WINTER_PBR_PASS_2026_12_23.md) and [close materials](PBR_CLOSE_POLISH_2026_12_23.md). First diagnose the actual bound data, then repair active surfaces without swapping good art broadly. No new texture source, model, layer, geometry, collider or LOD was added.

## Why the historical “418” is not a to-do list

The old CSV has 1,162 scene/surface records and 418 color-atlas/no-matched-normal records. Of those, **202** refer to the former dry-stone wall in the main yard (198 full-length parts plus four half-length records). The game's active fence is now MoLeFay ironwork and stone. The other **216** records represent 42 scene-source paths, 65 old material labels and 62 atlas references, not 216 distinct textures. For example, 27 dining-table and 22 kitchen-chair rows refer to two source filenames whose wood images are byte-identical; the clock, shelf and indoor door also reuse that content. Texture counts are not converted into material issues by multiplication.

## Live inventory

The shared no-window runtime loaded the main yard and five dream entry resources on Godot 4.8 Metal / Low. **8,149** material/surface observations across nine scene/camera states include repeated objects, hidden-by-occlusion candidates, and two camera stamps within the same level. The runtime confirms the active camera; the 'near' column means the node is visible in the tree and its bounding box (or MultiMesh sampled instance) is within the camera/frustum test, not a fully occlusion-correct pixel census. 'Normal bound' means a bound map and supported normal slot/use, not an assurance of a correct or attractive result. Dream 2 was sampled at cutscene entry only.

| State | Visible-tree surface records | Near/frustum candidates | Near with normal bound | Near color-atlas only |
| --- | ---: | ---: | ---: | ---: |
| Main yard, daylight portal | 1,482 | 92 | 71 | 4 |
| Main yard, bath threshold | 1,482 | 53 | 45 | 6 |
| Early dream, courtyard (`dream_0`) | 274 | 10 | 9 | 1 |
| Early dream, clearing (`dream_0`) | 128 | 20 | 6 | 13 |
| Red Room (`dream_1`) | 77 | 55 | 2 | 7 |
| Red Room (`dream_2`) | 9 | 2 | 2 | 0 |
| Snow Road (`dream_3`), entry | 2,220 | 4 | 3 | 0 |
| Snow Road, first drink | 2,220 | 38 | 8 | 20 |
| Festive dream, arrival | 257 | 8 | 3 | 4 |
| **Total observations** | **8,149** | **282** | **149** | **55** |

The near set also contains 54 constant/palette surfaces, 23 optical/unshaded surfaces and one generated CSG surface on the subtractive well aperture. The yard's main ground is properly assigned the snow finish. Do not blanket-assign the interior of a well, glass, an illustration, or silhouette cards just to raise the figure. **73%** of the 204 near observations with an atlas/normal classification had maps bound; this is a sampled ratio, not project-wide visual coverage. Exact case/paths checked for **485** referenced textures: no nonexistent source or case discrepancy.

Remaining visible cases: 15 conifer card observations in the main portal and dream forest (intentional foliage style and lighting stabilization); small logs and a lantern at the bath; one garage-area closed ROW atlas in the early dream (graffiti and paint, not relief); seven Red Room furniture/fixture samples that preserve their authored silhouette and photos; 19 chair/table aprons and legs plus one glass bottle in the garage; and four festive food/tableware instances. These are grouped for targeted art review, not identified as 55 confirmed defects. Existing mipless illustrated character normal layers were intentionally kept untouched.

## Corrected

- **Bath entry leaf:** active cabin shader previously normalized tangents without validating the imported frame and read both normal maps even beyond the near range. Guarded that basis, gave the narrow plank recess real shallow shading separate from the atlas, and scoped dry/wet normal response to the near distance. The existing ORM R is constant white, so it was **not** turned into fake AO. Same color atlas, door/handles and colliders. Shader samples: five before, at most five near now, three outside the detail range.
- **First Drink garage tabletop:** the actual `TheFirstDrink/Table/…/Top` was albedo-only, with fixed .88 roughness. The bound shader retains its exact atlas and adds dry wood micro-normal and roughness only to the top near the player. Up to two additional samples near; one sample at distance. Shared kitchen/dinner furniture, garage hinges, decal, stage objects and collision unchanged.

These changes assign materials to existing surface slots. Neither creates a draw surface, pass, instance, or model. Runtime batch counts include 135 Main yard groups in each view, 51 in the early dream yard, and 20 in Dream 3. No batch scene, count, renderer profile or LOD binding was edited in this integrity pass. Draw topology is unchanged by these edits; no claim of a hardware-wide FPS speed-up is made.

- **Near snowy asphalt import:** all three source maps had no mip chain despite mip-filtered sampling. Kept the PNGs byte-identical, configured all three for mipmaps and designated the OpenGL normal data correctly. Live editor MCP rescan/load accepted all three 512² maps. Direct decoding of the generated Godot `GST2` headers confirmed **9 subordinate mip levels + the base** for every map, where the previous count was zero. Compiled import footprint is 1,673,094 bytes (+390,124), with no source image bytes added and no extra shader reads. This is an import-data check, not a second GPU run or a claim that shimmer was measured away in every view.

The joint runtime verified the two close fixes' actual material slots and emitted nine `camera_mcp=true` observations. Its separate narrative suite flagged one father-ending/movement assertion; no shader/import/parse failures in the observations. Campaign-QA teardown warnings are not presented as zero errors, and this pass made no narrative edits. Windows/export and occlusion-correct material sampling are not covered.
