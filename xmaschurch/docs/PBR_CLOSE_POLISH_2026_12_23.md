# Close materials: second pass · 23 December

This pass starts after the [exterior pass](WINTER_PBR_PASS_2026_12_23.md), with the original checkout and existing source maps only. It fixes observed active material paths. It does not replace good authored materials to inflate the inventory, author new lights, change collision or layout, restyle distant scenery, or edit the casts.

| In-game place | Prior response / diagnosis | Current treatment |
| --- | --- | --- |
| Main: woodshed at the bath porch | The close roof boards used the same `chapel_slate` material as the church's stone footings; carving depth and cool coating read like an oversize noisy slab. | Isolated the five existing roof courses. The same registered slate color/normal/ORM gives quieter shallow seams, dry frost and a weaker lobe. The modifier fades away at distance. |
| Early dream wooded clearing (`dream_0` internally) | `LeftFork` and `SplitTwig` used the raw dead-tree atlas; the exact same mesh in the parish cemetery already had dry bark NormalGL and roughness. | Both existing clearing trees reuse that bark finish with no self-emission and distance-limited grain. Tree meshes, playable axe/stump and fall scene unchanged. |
| Red Room (`dream_1` / `dream_2`; festive handoff borrows this room) | Real procedural grout/zigzags, but only synthetic micro-roughness in the closest portion of the floor. Prior curtain and actor refinements already fit. | Reused registered Tiles002/Concrete034 texture data as fine ceramic pore/roughness on the existing tile outlines. The sample phase remains stationary; the authored subtle motion of the printed stripes is unchanged. No new pink/white hue or reflectivity across the whole floor. |
| Dream 3: FirstDrink garage | Existing nearby decorative leaf and hinge post had solid colors and constant high metallicness, unlike the already PBR imported moving door set farther down the road. | Two fixtures only: real rusty-iron NormalGL and roughness, ordinary enamel/oxide is mostly dielectric, a little metal where a stamped edge exposes the steel. No change to imported hinge animation, model, pouring/friend staging, or shot glass. |
| Dream 3: Cemetery memory | The cross read as four identical flat-color bars beside the earth and figures. | Weathered timber material reuses its matching relief. Grain follows each piece length, roughness remains at least .83. Plate, flowers, snow, characters, and layout stay as previously staged. |
| Festive dream | All holiday atlas objects used the same lacquer logic; the metric texture normal was being read as an unrelated mesh UV tangent. Example: carpet, dough and toys used the same shallow painted texture. | Six near-surface families: painted stock, cloth, baked dough, ceramic, older metal, and lacquered ornaments. Correct metric view-space normal projection, matte fabric/dough, controlled reflections on plates/toys, local AO. Original distant response, practical glow, sequence and authored support meshes maintained. |

## Existing texture provenance

- Woodshed slate: shipped Gothic-Like Structures color/normal/ORM already used by the parish. See [`refboard_world/SOURCES.md`](../assets/textures/refboard_world/SOURCES.md).
- Clearing bark: shipped JulioVII TreeBark_03 NormalGL and roughness on the existing tree atlas. See [`close_finishes/SOURCES.md`](../assets/textures/close_finishes/SOURCES.md).
- Red Room: shipped `shower_glaze_color_roughness` and `shower_glaze_n` from ambientCG Tiles002 / Concrete034, 256 px and matched. See [`refboard_world/SOURCES.md`](../assets/textures/refboard_world/SOURCES.md).
- Garage and memorial: existing `finish_library/iron.png` with `final_world/rusty_iron_n.png` and the licensed wood/relief pair used by `porch_timber.tres`. See [`ASSET_MATERIAL_IMPLEMENTATION.md`](ASSET_MATERIAL_IMPLEMENTATION.md).
- Festive finish: original holiday-kit atlas, existing painted bench ORM/normal, and already shipped `Fabric036_paired_gl` for the close carpet. Read [`ART_CREDITS.md`](../scenes/dreams/marusia_festive_dream/ART_CREDITS.md) and [`dream_opaque/SOURCES.md`](../assets/textures/dream_opaque/SOURCES.md).

No new image files, downloads, shaders from outside the project, geometry changes or separate project copies. `git diff --check` passes for the touched code and resource files. The attached editor MCP resolves the new material and linked scenes; `script.check` reports no diagnostics on the four edited GDScripts.

## Runtime acceptance

The shared no-window GPU pass exited successfully on Apple M4 / Godot 4.8 Metal / Low. Every active-family assertion resolved the expected material on the live node: woodshed roof, two clearing trees, both Red Room floors, the garage skin, the memorial timber, and 46 festive atlas assignments in the six material families. Three authentic 960×540 frames were captured through Runtime MCP (Red Room, close garage, festive table). No new shader, import, or script errors. The pre-existing debugger teardown and object/resource-retention warnings still appeared upon quitting. This is not a full narrative playthrough or a Windows build test.
