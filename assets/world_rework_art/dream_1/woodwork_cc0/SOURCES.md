# Woodwork geometry, material and licensing

- **Okki.goes.out, _Mossy Forest Floor_ free sample v1.3**: [official itch.io download](https://okkigoesout.itch.io/free-psx-forest-props-sample), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The downloaded free sample README confirms the free commercial/editable CC0 licence and original dimensions. The publisher marks it as authored by hand, no generative AI. The paid pack was not downloaded.
- Original `TreeStump.glb`, 56 triangles, and `FallenLog.glb`, 92 triangles, are genuine artist meshes. Here the original stump is retained with new bark and cut-face UV charts. The fallen log has its 20 moss-pad triangles omitted, retaining the 72 original wood triangles, and is rotated upright, normalized to measured bounds and re-UVed. The two split halves are represented by a 74-triangle section of this same real log: original wood surface clipped along its length with an added clean planar section. All fitted variants have base-centred unit bounds so game size is explicitly authored. The original source geometries, full atlas and ZIP are not embedded in this new folder.
- **Dimitrios Savva, Pine Bark**, [Poly Haven](https://polyhaven.com/a/pine_bark), CC0. [Official API](https://api.polyhaven.com/files/pine_bark) SHA/file metadata. Original 1K JPG diffuse, normal GL and ARM verified by publisher MD5 values below. The same image coordinates are kept; diffuse re-sized to 512² and lightly desaturated, GL normals normalized after filtering, AO and roughness in the original R/G channels, B=0 dielectric. This is photographed bark, not procedural colour or generated image.
- Sawn end and clean cleft materials reuse the existing **Tree End 003 / ambientCG** and **Rough Wood / Poly Haven** CC0 colour, GL normal and roughness maps from `assets/textures/refboard_rebuild`; see their [source notes](../../../textures/refboard_rebuild/SOURCES.md) for precise receipt (the same file is also recorded in `docs/refboard_rebuild/TIMBER_SOURCES.md`). The end/face material slots have separate UV directions. No new raster art generation.
- **Dimon Wolf, PSX – Axe2** ([itch.io](https://dimon-wolf.itch.io/psx-axe2), CC0) remains the original 160-triangle geometry and colour atlas plus the mapped steel/wood roughness-metalness mask already in the project; `hatchet_finish.tres` unifies the actual material for held/day/dream usage. See `docs/DREAM_1_HATCHET_SOURCE.md`. No altered weapon geometry, only visual positioning in the game.

| Original receipt | Digest |
|---|---|
| Free sample ZIP | sha256 `ac5dafd02a06a07f5a538348b48fcfcae3a779bf6b852959026e088c52f113df` |
| Original TreeStump.glb | sha256 `664d4019026420e87316267f49293a76891b30cc53f84e710141d43f885ff893` |
| Original FallenLog.glb | sha256 `38579450e0bd7197ab55b1a34a23086a5a5323cc04658414b3cb4a79f99c19ca` |
| Pine Bark diffuse 1K JPG | publisher md5 `7bb38cccfc647aeaf2f5b6488c815e75` |
| Pine Bark normal GL 1K JPG | publisher md5 `7b971070fc986e517b5d2795cec0f4e0` |
| Pine Bark ARM 1K JPG | publisher md5 `8f47278dc2643509cd1f9d9268214097` |
