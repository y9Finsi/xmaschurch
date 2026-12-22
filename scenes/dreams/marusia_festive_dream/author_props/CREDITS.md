# Festive dream: art for the feast and crossing

The source creators marked both itch.io releases below “No generative AI was used”. These props are adaptations of the artists’ existing triangulated meshes, not replacement geometry synthesized from a picture. The game adds the placement, material treatment, and (for the food) arrangement of the pieces. No illustration of borscht is projected onto the broth.

| In-game asset | Artist, original source, exact free release | Terms |
| --- | --- | --- |
| `bridge_axe.glb` | Ulan Cabanilla, [Wooden Axe 02](https://polyhaven.com/a/wooden_axe_02), [official 1K glTF download manifest](https://api.polyhaven.com/files/wooden_axe_02). The geometry and all three PBR maps came directly from Poly Haven, not an itch.io mirror. | [CC0 1.0, including redistribution](https://polyhaven.com/license); see `CC0-1.0.txt`. [The publisher excludes AI-generated assets](https://docs.polyhaven.com/en/faq). |
| `table_fork.glb`, `serving_spoon.glb` | chikievna, [Post-Soviet Retro Dining Asset Pack](https://chikievna.itch.io/post-soviet-retro-dining-asset-pack), meshes assets/meshes/dishes/fork.glb and spoon.glb from the original author archive; archive SHA-256 a22c95ff7843aad70f99ae1e31aaf55be54fbcc2fd159d534edb17d0f41d2c62. | CC0 1.0; see CC0-1.0.txt. |
| `beet_stew.glb` | Kenney, [Food Kit on itch.io](https://kenney-assets.itch.io/food-kit), same [author-hosted download](https://kenney.nl/assets/food-kit). `kenney_food-kit.zip`, **Food Kit 2.0**, dated 26 June 2024 in the included notice. Adapted `pan-stew.glb`, `beet.glb`, `onion-half.glb`, `whipped-cream.glb`, and `cabbage.glb`. SHA-256: `cdad90853682499b94c9fda2f87678b24bfd8f3264e0ed323f6b6a27fd7c6f6f`. | CC0 1.0; original archive notice reproduced in `Kenney-License.txt`. |
| Metal microfinish on the cutlery and enamel pan | Rob Tuytel, [Metal Plate 02](https://polyhaven.com/a/metal_plate_02), [Poly Haven's license](https://polyhaven.com/license). Reuses this game's aligned diffuse, OpenGL normal and ARM maps from `assets/textures/refboard_b4/`. | CC0 1.0. Original scan and author credited in the base game's `assets/textures/refboard_b4/SOURCES.md`. |

**Adaptations.** The axe keeps the original 2,218 triangles, UVs and corrected smooth normals. The 1K diffuse, OpenGL normal and packed AO/roughness/metalness images are shared by the worn steel and wooden handle; the material reads their different responses from those texels. The prop is rotated and resized for the 13 m crossing. Fork and spoon retain the original artist-made topology (80 and 100 triangles), scaled to the original landing envelopes. The UV atlas islands were remapped over registered 80×80 crops of the CC0 metal scan; diffuse and ORM were tuned for silverware and the OpenGL normal contribution was limited to .18. Godot uses the actual model triangles for the supporting surfaces. The soup is a modelled enamel serving dish with a liquid surface belonging to Kenney’s source dish, original pieces of stew, real beet pieces, onions, cabbage and a small sour-cream garnish. The edible surfaces and the ceramic/handle surfaces keep separate material names for gameplay; their shape and bounds can be tested independently. The four glTF binaries are self-contained and use Godot’s embedded image import; there are no external file paths in the GLBs.

All four models use metre-based Godot units. Positive Z faces the arriving player, negative Z faces the next landing. Fork, spoon and axe are positioned by their real landing centre; the dish origin is its bottom. Collision belongs to the level controller, not to the render assets.

**Wooden Axe 02: file receipt (SHA-256).**

- `wooden_axe_02_1k.gltf`: `c89b229b673b10e3e6af575f20478f0071a2a5e0b72d0f75ebac5a7d1f552ebd`
- `wooden_axe_02_arm_1k.jpg`: `135ba6e4d3fa8e0672f78ccea8f740a59e2eee4a6418296bd066dab3d11fce92`
- `wooden_axe_02_diff_1k.jpg`: `3e31ee8bd5deb7c059ada8c2943c84af44a03dbf470ec0b02e317d04d6bced40`
- `wooden_axe_02_nor_gl_1k.jpg`: `dcdffc034434dd640b620b5ef7a9e44992e62b46fd94beb476d32e1b27016ce2`
- `wooden_axe_02.bin`: `8af8b62e3e36b986cdb510b6e7b3fbcfffe3b030c408d89261351041ab69565f`
- Adapted `bridge_axe.glb`: `849f820e461c0a323f352be72185539b9479b118331ce6e359aa52c434d351e9`
