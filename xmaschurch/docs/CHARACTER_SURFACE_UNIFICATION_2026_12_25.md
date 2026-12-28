# Living character finish — unified 1.44 (second pass)

## Scope and implementation

The game uses **authored 2.5D paintings**, not volumetric models with unseen rear surfaces.
The production character profile exposes one common gain, `LivePaintingProfile.SURFACE_GAIN = 1.44`.
The actual finish binds the three distinct controls to that gain:
- normal relief depth = 1.44 (once; the former multiplication by legacy normal_strength is removed);
- rim response = 1.44;
- specular highlights = 1.44.

Contact, cel mixing, skin/material mask response and scene lighting remain independent.
Fixed, full-facing and Y-facing character cards use the same material pipeline.
Distance no longer multiplies rim/highlights to zero. Low graphics uses the same normal,
rim and specular response, but omits the optional extra stack contact-shadow taps.
The on-screen result still depends on the real light, art, tint, masks and story opacity.
These are material control gains, not a promise that every dark scene is equally bright.
No environment, vegetation, UI or unrelated prop material was globally overwritten.

The moving-normal layer stack uses the registration and SDF-backed fields authored for
its respective rig. A remote actor can render a single animated quad; that is a
deliberate LOD optimization rather than a second material style. Original Demoness
cards use the canonical composite normal specified against the exact normalized
source canvas; its 72-pixel daytime obfuscated crop has a matching registered crop
rather than the full atlas. Other non-atlas legacy cards have an interior-limited
pigment and silhouette normal field. The line displaces the real final alpha
transition, not separate layer contours and not a white dilation.
Only the newly exposed edge receives dark nearest-pigment ink; light and glow
remain weighted by authored coverage.

## Main character refinements

- Standing Angel: four registered complete original cels (idle, crossed, thinking,
  hair touch) share the common material and moving SDF stack. Asymmetric
  respiration, separate hair and feather movement, lips move only on actual
  dialogue glyphs (including the manual Angel captions). Blindfold and original
  eye art are retained; lips are a local bounded deformation of authored ink.
- Seated Angelessa: both original hand positions, fixed chair and planted contact,
  seven or more body regions with their independent bones and matching normal
  proxies. The change between cels includes a 0.20 s anticipatory shoulder/head
  gesture and a 0.96 s destination settle. The source drawings are different:
  the hand pose itself changes once; it is not a fabricated continuous in-between
  drawing. Both render viewports survive the change.
- Demoness: same original active rigs and four expressions. Staged/window-specific
  rim gain no longer receives the lower historical multiplier. All close/far
  presentations retain their independent story opacity, lighting and occlusion.
- Silhouettes remain silhouettes where the script intentionally conceals identity.
  No facial expression is invented for hidden or rear-only art.

## Verification to date

Actual production Angel scenes, authenticated Runtime MCP, original game project:
191/191 headless checks (all four standing lips, both seated poses and transition,
1.44 runtime uniform triple, Low Demoness, canonical and cropped one-quad normal).
A 10-sample CPU affine stress-composite, not a GPU pixel test, found the largest
internal fractional-coverage difference on the locked crossed-arm painting:
43 / 463,026 pixels (0.0093%); no continuous visible hole on the inspected sheet.
Other poses: hair touch 0, idle 3, thinking 0, seated cheek 0, seated lap 13.
These are severe coverage tests relative to the original opaque-core mask, not
an exhaustive guarantee over all future motion and camera angles.

A full shared Godot import returned exit code 0; existing unrelated asset path
case warnings and Godot editor shutdown leak warnings are recorded.
No source images, story scripts' text, projects or backups are deleted.
Windows and Android exports have not been claimed as tested.

## Integrated cast (all actual pose resources)

| Scope | Implementation | Independent verification |
|---|---|---|
| Cook and Watchman | Full original front / rear, actual arms and feet, cooked-item pose, nod and lantern using the common finish. Rear 7 art layers / 7 fields; 211,905 visible source pixels exact at rest. | 130/130 actual scene MCP; zero internal gaps in five rear stress phases. |
| Day 2 Demoness on the branch | Canonical ten-bone color compositor used only through its alpha; authored knee geometry / concealment retained. It is intentionally not a new exposed face. | 8/8 actual builder Runtime MCP. |
| Parish / ghosts | Seven front and seven high-resolution original rear rigs, the exact low-resolution distorted authored Silent cel, left/right apparition mirrored correctly; full near joint animation for walking and seated variants. Near cap remains one pair of viewports, most far figures one quad. | 109/109 real main+Day4, four Day1 branches zero failures. |
| Snow Road / family / memories | 33 studio slots: five established registered family poses, 21 additional author poses recovered into 147 packed art regions / 126 fields, and seven reused parish rigs. Mother is separate from Liza. Full near rigs including fitted seated, mirrored, bus, cup and swing; one visible surface for hybrid compositor with original story geometry and prop overlays. | 735/735 all Tableau poses, 592/592 actual configured family/special scenes. |

The tests overlap: do not add these independent counts together as unique
characters, unique source drawings, or independent end-to-end assertions.

**Native Metal production QA** (Apple M4, Godot 4.8, real Forward+): 203 Angel /
Demoness + 96 integrated assertions = 299/299, including 36 screenshots, exact
Low and normal modes, actual church queue, one-quad 24-person crowd and the four
actual special hybrid presentations. Inspected full-size Angel and grouped
guard, Cook front/rear, family, parish and hybrids. No continuous white halo,
blank/double card or visible continuous seam in those inspected views.
The same native process also drove actual Dream 1 from axe to Day 1 wake. Two
historical `profile.relief==1.08` test assertions logged because the intended
new value is 1.44. The gameplay still reached both authored seated poses, one
shift, lip motion, stable camera, final drop and player control; the actual
route reported `failures=0`, process exit 0. The stale test was corrected to assert 1.44 triple. The complete **actual
story route was rerun headlessly** afterward: exit 0, both corrected
`DREAM1_QA ANGEL finish` checks passed, both poses/one shift/real lips and stable
camera passed, and the same Day1 wake result printed `failures=0`. It had only
known exit-time ObjectDB cleanup warnings; no assertion or script error.
Do not equate the old assertion with a game crash.

Native focus guard: 6064 foreground checks / 3041 Quartz checks, 0 target
foreground, 0 visible target and 0 target activation; audio disabled. User app
was neither killed nor focused by the fixture. The same known decal atlas
warning in `world_practical_air.gd` and debugger unregister cleanup appeared;
neither is a character shader compilation error.

36-frame sample at the same actual church camera point: near rig GPU p50
13.60 ms vs. hidden 12.93 ms; p95 29.51 ms vs. hidden 14.40 ms. Isolated
24-card crowd fixture p50 1.95 ms, p95 2.37 ms. Neither is a general whole-game
frame-rate guarantee. VRAM in the church sample (all live scene resources)
was 937 MiB, not the memory cost of a single actor.

### Explicit constraints / remaining differences

* No drawn 3D backs added where source art has none; authored front/rear exist
  only where provided, otherwise viewing angle remains a living 2.5D card.
* The 64x96 historical expression placeholders are not substituted for the
  author's high-resolution canonical front illustrations. Genuine distortion
  cel is retained where it is story-critical; other cues use bone movement.
* Children receive restrained neutral breathing, clothes and joints only; no
  gaze/eye flirt, invented facial features, or adult motion.
* Dark story silhouettes, black faces, two drawn special hand positions and
  brief legacy star-release inverse relocation remain faithful to authored cues.
* Far actors use their original one-quad LOD, shared material and animated edge;
  the full registered rig is available when close/studio, not 24 simultaneous
  SubViewport pairs. Low's optional contact taps are skipped, not the 1.44 gains.
* True skinned 3D first-person arms use appropriate cloth/material relief,
  not a paper outline on a real 3D mesh.
* Native visual checks cover the sampled views and story leg; Windows/Android,
  long-play FPS and every possible interpolation are not certified.
* The original Tower scene also casts the `liza_seat` drawing as the mother
  seated variant, whereas her standing apron art is the separate `mother` rig.
  The atlas alias is intentional in the existing story, not a renaming of
  Liza. At the maximum-strength 1.44 material, a thin internal shirt shoulder /
  sleeve relief highlight in that seated cel is still noticeable in the studio
  close view; the rest color registration is exact and there is no white outer
  outline. It is an opportunity for further hand-tuned shared garment normals.


## Character Atelier / video
The original project now contains `res://tools/character_atelier.tscn`, an
interactive studio for the 70 catalog entries including the ensemble and
registered story poses. Open with Godot F6; left drag orbits, scroll zooms,
left/right arrows browse, L changes the light, Space demonstrates the cue,
C lowers the view, R resets, P pauses, A toggles automatic movement, H hides UI.
The studio is not a new game level; underlying production actor resources
are loaded directly. It does not pretend an undrawn back is a new painting.

A silent 1280×720 H.264 MP4 uses 30 fps, 4,254 actual Metal-rendered frames
and 70 chapters (2 min 21.8 s). The capture/encode was verified, and the one
horizontal couch pose identified as cropped during visual review was
re-framed and captured again (57 frames, replaced in the final video).
Full capture watchdog observed 10,580 foreground and 5,291 window polls:
0 target focus, 0 visible target and 0 activation. The interactive scene
was independently checked through 11/11 real UI input events.
