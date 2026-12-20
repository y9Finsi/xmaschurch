# Stage 3 model sources

- `gable_angel.glb`, `altar_crucifix.glb`, `bath_stove.glb`, `single_bed.glb`: original geometry, materials and vertex weathering authored for Xmaschurch. Rebuild with Blender 5.x: `blender --factory-startup -b --python-exit-code 1 -P assets/world_rework_art/build_models.py`.
- Angel: original cross-bearing pose and wings based on the brief and user photos for composition only. No Sketchfab files, scan, or texture were imported.
- `station_carrying.png`: Albrecht Dürer, *Christ Carrying the Cross*, ca. 1498, woodcut, The Met, public domain. [Collection record](https://www.metmuseum.org/art/collection/search/388412).
- `station_crucifixion.png`: Albrecht Dürer, *The Crucifixion*, 1511, woodcut, The Met, public domain. [Collection record](https://www.metmuseum.org/art/collection/search/388026).
- Existing spruce retained for the chapel Christmas tree; no new dependency or license.

## Style and placement pass

- Active altar sculpture: original `gable_angel.glb` moved indoors. Its original source and build recipe above still apply. The earlier exterior star/holiday dressing and the earlier altar crucifix/Stations artwork are no longer active in the main level; source files were kept for reversibility.
- `art_pass/angel_palm.png`: Cherubino Alberti, *Winged angel holding a palm*, The Metropolitan Museum of Art, public domain. [Museum record](https://www.metmuseum.org/art/collection/search/651746).
- `art_pass/angel_cross.png`: Claude Mellan, *An Angel Indicates a Cross to a Man Kneeling*, The Metropolitan Museum of Art, public domain. [Museum record](https://www.metmuseum.org/art/collection/search/392359). Both plates were cropped, sized and toned for this scene.
- `art_pass/choir_pew.glb` and its Godot-imported texture: `SM_Pew_01` from MoistyShnoz's [Low Poly Horror: Haunted Church free sample](https://moistyshnoz.itch.io/low-poly-horror-haunted-church-ps1-style-100-assets). The downloaded demo's `License.txt` permits personal/commercial project use and modification; it prohibits selling, sharing or redistributing the source or modified files standalone or in an asset pack. The project uses one scaled, matte-adapted copy (116 triangles) and its fitted collision, not the sample archive. Do not redistribute this source as a standalone download.
- `scenes/church/roof_timber_art.gd`: original art generated in Godot. Ladder, support brackets, both timber beams, end grain and directional low-resolution wood are produced by the scene script; no outside texture or paid asset.
