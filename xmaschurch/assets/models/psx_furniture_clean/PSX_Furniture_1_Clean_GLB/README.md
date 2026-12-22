# PSX Furniture 1 (GLB)

52 low-poly PS1-style horror models for an abandoned care home, retirement flat or old house, as ready-to-use .glb
files: 38 pieces of furniture (armchairs, sofas, tables, a CRT TV cabinet, a grandfather clock, beds, wardrobes,
storage, lamps and rugs) and 14 building tiles (papered walls, window and door walls, a door, carpet floors and
ceilings) to build the rooms.

Everything is aged and grimy: water stains with dried tide lines, drip streaks, grime in the crevices and corners,
dirt rising from the floor, dust on top faces, smudges, black mould on the walls and ceilings, rust on metal, and
dark stains soaked into carpets, rugs and seats, all in faded, yellowed colour.

Each .glb is self-contained, with its texture embedded: one texture per model (128 to 512 px, 32 colours,
dithered, 15-bit colour, nearest filtering already set), baked so the wear sits where it would and doesn't repeat
across a surface. Drop them into Godot, Unity (with glTFast or UnityGLTF), Blender, three.js or any other glTF 2.0
engine. Models have 12 to 3,910 triangles each.

## Downloads

| Download | What's in it |
| --- | --- |
| `PSX_Furniture_1_GLB_itch.zip` (main) | `GLB/`: the 52 horror models. `PSX_Furniture_1_sheet.png` shows them all. `Example/rooms_example.glb` (and `.blend`): a lounge and a bedroom built and furnished only from them. |
| `PSX_Furniture_1_Clean_GLB_itch.zip` (optional) | The same 52 models before the ageing, in two looks: `GLB_Clean/` with painted 32 px textures (16 colours) and `GLB_Photo/` with 64 px textures rebuilt from CC0 photos. Their sheets and example rooms are included. |

## What's in it

| Group | Models |
| --- | --- |
| Lounge (23) | armchair_care, armchair_wingback, recliner_chair, sofa_floral_2seat, sofa_chesterfield, rocking_chair, footstool, coffee_table, side_table_round, nest_of_tables, card_table, magazine_rack, tv_cabinet_crt, piano_upright, grandfather_clock, floor_lamp, bookcase, display_cabinet, sideboard, rug_oval_braided, rug_rect, wall_shelf_1m, coat_stand |
| Dining (4) | dining_table, dining_chair, tea_trolley_oak, welsh_dresser |
| Bedroom (11) | bed_double, bed_double_rose, bed_double_blue, bedside_cabinet, chest_of_drawers, wardrobe, linen_cupboard, dressing_table, cheval_mirror, writing_bureau, blanket_box |
| Building (14) | wall_lounge_2m, wall_lounge_1m, wall_lounge_window, wall_bedroom_2m, wall_bedroom_1m, wall_bedroom_window, wall_partition_2m, wall_partition_door, corner_post_house, door_house, floor_lounge_2m, floor_bedroom_2m, ceiling_house_2m, ceiling_house_light_2m |

The night lighting, flashlight and fog in the screenshots belong to the example scene, not to the models.

## The horror models

Glass, mirrors and the bulb keep their own materials; everything else on a model is one matte material with its
baked texture. The 2 m wall, floor and ceiling tiles each carry one set of stains, so a long run of the same tile
repeats every 2 m; turn or mirror tiles to break it up.

## The clean variants (optional download)

The same models, node names, pivots and moving parts, so a clean model drops in where a horror one was (for a room
before it went to ruin, say). Their UVs tile a small swatch instead of using one texture per model, so textures
don't swap between the horror and clean models.

- `GLB_Clean/` has the original painted textures: 32 px (64 px for prints such as rugs and book spines), a
  16-colour palette, dithered, 15-bit colour.
- `GLB_Photo/` has the same 52 models with textures rebuilt from CC0 photographs, closer to the photo-sourced look
  of real PS1 games: real wood grain, fabric weave, leather, carpet pile and paper grain under the same colours and
  prints, 64 px, still 16 colours. Its geometry and UVs match `GLB_Clean/`, so those two folders swap or mix.

## Credits

All textures from [ambientCG](https://ambientcg.com), CC0 1.0 (public domain).
- Wear on the horror models: Concrete044C, Leaking017B, SurfaceImperfections013, PaintedPlaster012, Plaster007,
  Rust009 and Ground111.
- Photo surfaces (the horror models are built on these too): Wood026, Wood048, Wood049, Wood067, Fabric032,
  Fabric034, Fabric036, Fabric045, Fabric081A, Leather011, Leather025, Metal048A, Carpet012, Carpet015,
  Wallpaper001A and Plaster004.

## Conventions

- Metres, Y up (the glTF standard).
- The front faces +Z, with the origin at the base centre. `wall_shelf_1m` has its origin on the wall, at its back.
- **Moving parts** are child nodes with their pivot at the hinge or axle: the doors on the wardrobe, linen
  cupboard and TV cabinet; the bureau's fall front; the dressing table's mirror wings and the cheval mirror's
  glass; the clock's pendulum; the recliner's footrest; the tea trolley's castors.
- Checked as a game engine draws them: no z-fighting layers, no missing back faces, no inverted normals and no
  floating parts.
- No collision meshes are included.

**Building tiles** snap together on a 2 m grid:
- **Walls** are 2.6 m high and 0.1 m thick, centred on the grid line. Each runs along +X from its origin, which is
  on the floor at its left end. Both faces are papered and skirted, so a wall can face either way.
  - `wall_partition_2m` and `wall_partition_door` have the lounge paper on +Z and the bedroom paper on -Z, for the
    wall between the two rooms.
  - `door_house` fits the doorway in `wall_partition_door`: its origin is its hinge, 0.556 m or 1.444 m along that
    wall from the wall's origin (either jamb).
  - The window walls have their sill board on +Z, the room side.
- **corner_post_house** goes on every corner and T-join, at the grid point. It covers the walls' ends and skirtings.
- **Floor and ceiling tiles** cover 2 x 2 m from their origin, towards +X and -Z.
  - The floor's top is at its origin.
  - The ceiling's underside is at its origin, so place ceiling tiles 2.6 m up.
  - The pendant light's bulb glows but gives no light; add a light under it.

## Using them in Godot

1. Copy the GLBs into the project.
2. Keep texture filtering on Nearest, with mipmaps off for the full shimmer.
3. Add collision in the import settings (simple convex for small pieces, trimesh or boxes for big ones).
