# Winter exterior materials pass

## Scope and evidence

The existing material inventory provided 1,162 scene/surface rows. Of those, 389 already bound a relief map, 110 were optically special surfaces (glass, cutouts, masks, VFX), and 418 recorded color atlases without a verified matching normal. It is not a current asset count: 198 of those color-only rows were the former two-surface dry-stone fence, which the current game has already replaced with the MoLeFay ironwork and a registered sandstone finish. Many kitchen/church interior resources also have newer overrides than the inventory. No blanket replacement of good interiors, 2D layers, signs, glass, bloom, far geometry, or authored illustration atlases was done.

| Active surface family | Material change | Protected behavior |
| --- | --- | --- |
| Yard powder and trodden snow | Near-tint and relief read on the base snow, tight/rough wet transition on the path rather than lacquer, near terrain sample pattern, no path self-emission. | Terrain mask tapers to zero before the playable yard edge and beyond 21 m from the camera. Original geometry, task states, footprints and grass/road route preserved. |
| Parish masonry and surroundings | Pore contrast from matched masonry ORM, ambient-only contact, matte wet masonry and roof slate; cooler old timber with local light rather than additive fill, less close stone/soil self-fill. | Window lighting and narrative phase controlled separately; no structure, silhouette or LOD edit. |
| Exterior buttress ashlar | CC0 itch.io stone Albedo/OpenGL Normal/ORM in separate metric resource. | Only exterior buttress boxes; altar and fixtures retain their finishes. |
| Bath cabin | Original UV color, matched seam relief, selective weathering of exposed logs/planks, roughness and frost separately on the roof. | No roof/snow mesh; no lamp control or interior material change. |
| Yard conifers | Close opt-in crown shelves and lower self-fill. | Existing material, alpha silhouette, geometry, animation and distant cards remain; roughness metadata is bounded but card specular remains disabled. |
| Fence, yard and cemetery stone | Close-only sandstone ORM AO and rough mineral film on the existing iron-and-stone fence; close-only mineral microstructure for boulders. | No gate mechanics, geometry, far palette, statues, animated poses, or lamp surfaces touched. |
| Dream yard and garage | CC0 photo-scanned snowy asphalt uses its metric albedo/roughness/normal/AO near the old worn tyre lanes only; small exposed garage fittings receive a muted itch.io steel PBR set. | No route layout, decals, asphalt detail past 19 m, painted doors, or alternate dream palette changed. |

New files: 9 texture maps at 512² (1,763,100 source bytes), plus Godot import metadata. Sources, derived channels and rights are listed in [the texture attribution](../assets/textures/winter_pbr_2026/SOURCES.md). `git diff --check` passes for the touched code and resource files. The attached editor MCP resolves the imported material dependencies and reports the changed GDScripts valid with no diagnostics. Visual and performance evidence is tracked in the separate runtime QA pass; resource parsing is not a substitute for that test.
