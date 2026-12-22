# Rectory bedroom and kitchen: sources and rebuild

All furniture and relief in the three new GLBs were modeled for **Xmaschurch** (iron bed, faceted pillow and quilt, drapery, trim, chest, nightstand, lamp, kneeler, pantry, enamel fridge, kettle and shelf hardware). The only outside content inside these GLBs is albedo derived from the four CC0 scans below. They were downloaded from the publisher, not from a screenshot, asset mirror, model viewer or design photo.

| Downloadable source | Authorship | Use / adaptation |
| --- | --- | --- |
| [Painted Plaster Wall](https://polyhaven.com/a/painted_plaster_wall) · [1K diffuse](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/painted_plaster_wall/painted_plaster_wall_diff_1k.jpg) | Amal Kumar | Limewash, chalky olive dado and a base for appliance enamel and weathered metal. Retiled and palette-mapped. |
| [Wood Table Worn](https://polyhaven.com/a/wood_table_worn) · [1K diffuse](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/wood_table_worn/wood_table_worn_diff_1k.jpg) | Dimitrios Savva (photography), Rico Cilliers (processing) | Dark and scrubbed wood, shelf, drawer, cross, trim, bread board and drab kitchen paint. Altered colors and UV scale. |
| [Rough Linen](https://polyhaven.com/a/rough_linen) · [1K diffuse](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rough_linen/rough_linen_diff_1k.jpg) | colormass (photography), Rico Cilliers (processing) | Pillow, ticking, quilt, window fabrics, runner, shade, and tea cloth. New worn color, edging, and pattern painted over the weave. |
| [Rounded Square Tiled Wall](https://polyhaven.com/a/rounded_square_tiled_wall) · [1K diffuse](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rounded_square_tiled_wall/rounded_square_tiled_wall_diff_1k.jpg) | Charlotte Baglioni | Dirty ivory ceramic on the work wall, plate stack and an enamel tin. Reduced contrast and recolored. |

[Poly Haven’s Asset License](https://polyhaven.com/license) releases all four assets under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), permitting commercial use, modification and redistribution without mandatory attribution. The preview and reference images on the source sites are not texture inputs. The repo’s already-installed clock, kitchen table, chair, pendant, jug, wardrobe, mug, toaster and bread remain under their own original provenance; see [the prior art review](../../../docs/final_art_rooms_review.md).

## Visual reference only (not included in game)

- [Codman House bedroom, CP-345](https://www.historicnewengland.org/explore/collections-access/gusn/374601) · [archival image](https://images.historicnewengland.org/iiif/3/474364/full/655,/0/default.jpg), photograph by Thomas Newbold Codman, c. 1895. The contrast between a metal bed, pale fabric, patterned plaster and dark case furniture informed the room. The drawn curtains make the north window read as a real aperture, but leave the central narrative sightline clear.
- [Fairbanks House kitchen, H-1484b](https://www.historicnewengland.org/explore/collections-access/gusn/379332) · [archival image](https://images.historicnewengland.org/iiif/3/480815/full/655,/0/default.jpg), Halliday Historic Photograph Company, 1890–1939. A slim work zone with storage arranged on the wall, everyday pots/dishes and a separate wooden table informed the grouping. The photos are links only; no pixels or other files from them are present in the game.

## Rebuild

With Python 3.10+ and Pillow installed, download the four linked 1K diffuse JPEGs into a scratch directory. Use the original basenames, except save Painted Plaster Wall as `plaster.jpg`. Run from the Godot project root:

```sh
python3 tools/build_rectory_rooms.py /path/to/source-textures assets/world_rework_art/house_rooms
```

Import the generated GLBs with Godot’s normal editor import and keep the checked-in Embed as Uncompressed option. Authored diffuse maps are JPEG-encoded inside the source GLBs at 256² and use point filtering with mipmaps; imported scenes remain self-contained. The renderer never fetches external assets. Interactive bounds are in `main.tscn`, independent of these visual meshes. `iron_bed.glb` is bed-local (+Y up, head toward −Z); the other two are room meshes in scene coordinates with named mesh groups.
