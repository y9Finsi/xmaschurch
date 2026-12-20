# B4 material candidate, full route (staging)

A/B uses the same Ilya direct lights in both private clones. B4 is only material resources and their surface bindings. No story, timing, navigation or collision change. Candidate can be accepted individually by source file; not all instances are visually confirmed by room shots.

| Location | Implementation and physical separation |
|---|---|
| Nave | Loafbrr pavers color derivative and original aligned ORM/NormalGL, native authored mesh UV. Honing beside the runner only, not on every paver or seam. Real masonry neutral hue and capillary bands with roughness from registered ORM, no cold fake tint. Existing per-role benches/lectern measure actual wood response. Doors preserve earlier B2 path. |
| Day 1 kitchen | New Red Brick Floor registered maps (1.9 m). Replaces manufactured sin/pixel-noise floor completely. Back splash glaze uses registered ambientCG Tiles002 inner-tile color and relief, original modular grid but less homogeneous artificial detailing. Only used polished oak top, ceramic rim and the faucet are allowed broader specular lobes. Cook/routine unchanged. |
| Day 1 bedroom | Original wood, plaster, fabric atlases retain UV layout. Quilt warmed against filtered runner and linen, pine shows worn finish rather than the same satin as paper and wool; tested with cold window and amber table. Casing and layout unchanged. |
| Bath | Registered ungrouted ceramic patch on modeled cells; dry mortar is separate. Local wetness limited to footprint beside riser; existing paired gray cast body separated from brass. Floor satin prohibited on dry timber. Legacy transparent decorative floor atlas stays transparent. |
| Courtyard/cemetery | Well limestone no longer emits blue fill, retains its registered base/normal and actual light. Porch melted slush specular only beneath the sill, dry grit at fringe. Exterior iron adjusted only by role. Cemetery trail B2 remains matte; tracked slabs and source normal are owned separately by Kolya. |
| Dream 1 | Clear window dielectric remains transparent; no billboard reflection, no fabricated height/layers. Garage roof metal physically registered diffuse/ARM/GL, raw oxidized steel only, preserving mural leaves and the scripted portal. Residential asphalt B3b is independent (first B3 rejected) and not included without separate visual proof. |

## New licensed sources

- [Poly Haven Red Brick Floor](https://polyhaven.com/a/red_brick_floor), Charlotte Baglioni, CC0; [files API](https://api.polyhaven.com/files/red_brick_floor). Scan extent 1.9 m. Albedo, NormalGL and ARM remain registered after same Lanczos resample to 512²; GL normals are re-normalized, never computed from diffuse. Linear ARM R/G/B: AO, micro-roughness, metalness; clay remains dielectric.
- [Poly Haven Metal Plate 02](https://polyhaven.com/a/metal_plate_02), Rob Tuytel, CC0; [files API](https://api.polyhaven.com/files/metal_plate_02). Scan extent 2.0 m. 512² Albedo, NormalGL and ARM. Correct light response of exposed conductors vs rust, no material fake reflective plane. PNG derivatives use mipmaps, no alpha bleed and no generated AI. User photographs were used only as references.

Only the six derivatives and matching import sidecars belong in assets/textures/refboard_b4; source images stay outside project. Copy this provenance as SOURCES.md, or keep with review, not in player export.

Transfer split: B4_CORE_KEEP_STOCK_FLOOR.patch deliberately leaves the kitchen's stock fired-clay procedural material in the game after evaluation. Only the three Metal Plate 02 PNGs and their matching imports are required by CORE. B4B_OPTIONAL_RESCALED_FLOOR.patch plus three Red Brick Floor map derivatives are not recommended for B5; the scans and comparisons are available if tuning a future alternative. Both patches were checked individually on their named baseline.
