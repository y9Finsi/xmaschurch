# PanelkaPack / Dream 1

- Creator: Kureca. Source: https://kureca.itch.io/panelka-pack (asset page: “CC0” and “No generative AI was used”). CC0 dedication https://creativecommons.org/publicdomain/zero/1.0/. Attribution is not required, but recorded here.
- The archive was retrieved through the creator’s normal free itch.io Download, verified file-by-file against the ZIP directory CRCs with Python, SHA‑256 `98b1c3358489a77db2177d543ef2f3f6d1447265a3cb478a26bea720f85eb320`. The 173 MiB archive stays in intake; scoped additions are 2.4 MiB.

| Material | Originally in archive | Project treatment |
| --- | --- | --- |
| Cast wall concrete and entrance canopy/roof/steps | `Panelka/Panels/PanelWallwPlinth{diffuse,normal,roughness}.png` 1280² | crop all three identically (24,55)-(1256,829); keep concrete and omit the red plinth line that would otherwise repeat halfway up every storey. 640×402. World-anchored, mirrored seams with normal sign compensated; close wall uses a 3.05×1.95 m repeat and porch 2.03×1.32 m. Authored seam pieces/windows retain their materials and silhouettes. |
| Passage whitewashed brick lower masonry | `Panelka/Walls/Bricks/Bricks1{diffuse,normal}.png`, `Panelka/Walls/Bricks/Brick1roughness.png`, 512² | Registered full maps resize to 384²; tile 0.76 m; use no reflection above the physical baked roughness range. Only the lower brick on the passage geometry, not the whole building. |
| Main entrance steel door | `Panelka/Doors/GreenMetalDoor{diffuse,normal}.png` 664×931 | matched crop (329,144)-(619,767) away from the photographed latch and hardware, 240×515. Existing bevel and physical hinge, handhold, transom and bolts. Matte oxide/old paint dielectric, roughness 0.79; asset supplies no roughness map. |
| Neighbour wooden doors | `Panelka/Doors/WoodenDoor2{diffuse,normal}.png` 1069×2534 | matched crop (231,1408)-(607,2303), 224×533; most authentic sound section of the wood clear of original pull/brace, mapped to existing front/back face and retaining in-scene ironmongery, instance tint, sizes and physics. Dry roughness 0.88; asset supplies no roughness map. |

The albedo and relief are file-registered originals after matching crop/rescale, not albedo-derived normals. No stage/window illumination baked into them, no II-68/II-68night facade photo, no replacing the PODYEZD baked stairwell assets, main apartment padded 47 atlas, commercial geometry, real pane geometry, snow, UI, or story. Kureca’s RGB contribution is color sampled as sRGB; author normals and roughness are linear. No exports/commits.

Staging install: check then apply `PANELKA_DREAM1.patch` in matching B5/B6 project; unpack `panelka-additions.tar` directly in the same directory and let Godot reimport. This bundle has only the project engine files, not the source ZIP, Godot import cache or QA tools.
