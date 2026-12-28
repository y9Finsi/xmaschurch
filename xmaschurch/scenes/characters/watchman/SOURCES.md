# Articulated Watchman

Original art: `assets/textures/characters/watchman/watchman_hooded.png`.
The author's five `Gemini_Generated_Image_136675f44a7a8eaf*.png` files
supply the lower cloak, repaired chest/coat, staff and hand, lantern sleeve,
and hood with face. An earlier lantern cut is retained as a registration
reference and contribution. The original drawing's visible RGBA is
recombined exactly at rest; supplied hidden coat paint is used at the joints.

- Five painted layers on the original 1856 × 2166 canvas. The staff tips are
  planted, the hood nods, and the lantern sleeve has a separate hinge.
- The Day 0 `Figure.material_override` /`nod` contract and capsule collider
  are unchanged. The shared finish's lantern glass and the original 3D
  light share one bounded pulse. The 3D light follows the moving glass.
- 464 × 542 painted viewport with half-resolution synced normals at 24 Hz;
  inactive actors stop both passes.
- Full-canvas sources: `assets/textures/characters/watchman/sliced/rig_v2`.
  Trimmed runtime pieces, packed normals and relief manifest:
  `assets/characters/watchman_rig_v2_opt`.

The assets can be rebuilt with `tools/build_cook_watchman_rigs.py` from the
author's original PNGs using Pillow, NumPy and OpenCV, then with the common
`pack_character_rig.py` and `build_relief_library.gd` tools. The production
project has no Python/OpenCV dependency and never writes to those inputs.
