# Dream 0 entrance asset provenance

## Geometry and rights

- **PODYEZD PSX**, endivMi: https://endivmi.itch.io/podyezd-psx . Publisher-provided archive `xc_d0_podyezd_author.zip`, SHA256 `3af6b4f091bc447aa8e9ed561f82238e5e92a528fc5d803d4723d5feac3006f3`. The accompanying author license permits personal/commercial use and modification; it prohibits selling/sharing/redistributing the assets themselves, including modified versions. Finished game usage subject to the license's non-extractable asset condition. Credit appreciated. Do not publish these derivatives as standalone assets or a public source asset pack; obtain permission if an open repository or extractable packaging is required. The source PSX atlas/pixel textures are not included or used here.
- `geometry/POD_*.glb`: adapted original step, rail, door, window/radiator, lamp, landing, mailboxes, electrical panel, elevator components and other modular PODYEZD geometry; material surfaces split and reprojected into metric UVs. Assembled on five floors of 2.553 m pitch. Compact T hall comprises a shared landing for four apartments, X-aligned elevator bay, switchback stair and external window.
- **Soviet Panel House** by mrsanya333: https://sketchfab.com/3d-models/soviet-panel-house-75dc0bb868f64b9f920d3b85f307886c (CC BY; see the exterior estate attribution). `hero_shell.gltf` and `mrsanya_door.gltf` derive from the same exterior, with 10 original triangles extracted/removed to make the actual door and staircase glazing openings; the original photo atlas remains in the existing exterior directory. The separate interior-only illuminated-room impostor mesh is clipped against the sixth-floor stairwell volume, local x[-3.40,-.30], y[14.00,16.60], z[.15,6.32]. Of 431 source interior triangles, 73 intersected this clipping volume; their 87 exterior portions remain, resulting in 445 triangles in the replacement mesh. The clipping reconstructs the original exterior portions of the four backing triangles temporarily removed earlier. Every exterior facade/door/window primitive is unchanged, and the original source asset is untouched. No corresponding interior-impostor triangles intersect the playable first through fifth stairwell floors. No remake of the facade from generic cubes.

## Photo-scanned PBR surfaces

- [ambientCG PaintedPlaster017](https://ambientcg.com/view?id=PaintedPlaster017), CC0: upper wall plaster; texture maps 1K JPG Color, NormalGL and Roughness. Original official ZIP SHA256 `bae0380d82b6ccac8943b4980417cb3c9de5c896218339c108056f1dfb8e886c`.
- [ambientCG PaintedPlaster006](https://ambientcg.com/view?id=PaintedPlaster006), CC0: lower painted wall, tint adjusted in engine. 1K JPG Color, NormalGL, Roughness. Original official ZIP SHA256 `fd622afe5f601f3f31eb5c1ab1484dba99b698b857d70b7820a31d7275f74ded`.
- [Poly Haven Old Mosaic Floor](https://polyhaven.com/a/old_mosaic_floor), Amal Kumar, CC0: terrazzo landing; official 1K diffuse, normal GL and roughness (`mosaic_*`).
- [Poly Haven Concrete Wall 009](https://polyhaven.com/a/concrete_wall_009), Charlotte Baglioni, CC0: cast concrete steps/landings (`cast_*`), official 1K diffuse, normal GL and roughness.
- [Poly Haven Concrete Floor 01](https://polyhaven.com/a/concrete_floor_01), CC0: acquired for comparison; `concrete_*` unused by the final material palette.
- Existing project materials: `refboard_b4/metal_plate_02_diff.png`, `_nor_gl.png`, `_arm.png`; `finish_library/wood.png`, `final_world/dark_wood_n.png`; `materials/finish_library/binding_leather.tres`. These are reused, not newly acquired.
- No generated textures, smoothing of PSX image atlases, or new audio.

## Architectural reference (not exact building identification)

- *Perspectives of Science*, no. 4(187), p.151, Fig. 6, typical 1-464Д plan: https://moofrnk.com/assets/files/journals/science-prospects/187/science-prospect-4%28187%29-main.pdf#page=151 . Shared transverse T landing, lift beside stair landing, four apartments onto one hall.
- BelNIIS, typical series 90, 2005, p.76: https://lidermsk.ru/media/documents/12/121ce2ee0b2fa1414ba2a84b885b0625.pdf#page=76 . Compact shared stair/lift landing, four apartments and services. The in-game plan adapts these principles to the actual mrsanya facade. It does not claim that the source building is a particular exact series.
