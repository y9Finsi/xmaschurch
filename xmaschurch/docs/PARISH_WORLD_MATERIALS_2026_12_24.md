# Nave, façade and glazing — 24 December

## Observed before the change

Lower West nave module: 3 m wall, original atlas UV x≈0.5–1, while the
neighbouring 6 m apse rose uses x≈0–1. Eight 6×6 m nave panels reset UV
0–1 each; adjoining choir steps and porch floors used an unrelated 128 px
triplanar material. 35 entrance, apse and nave window/portal frames still used the
untuned Gothic kit trim.
Original ritual-glass material supplied the story-actor atlas only: no
normal or roughness texture. The rose and West story pane have actual
front **and** back faces, so their culling should not be disabled.

## What changed

- Two registered CC0 scans, six maps, import metadata and [credits](../assets/textures/parish_detail_2026/SOURCES.md).
  Official material sources: [Church Bricks 03](https://polyhaven.com/a/church_bricks_03)
  and [Monastery Stone Floor](https://polyhaven.com/a/monastery_stone_floor).
  Pigment normalized to the current limestone palette. Both actual OpenGL normal
  maps 1024², two sRGB colours 1024², two linear AO/roughness packs 512²; all
  six have mipmaps and 3D VRAM imports.
- One metre-space chart instead of arbitrary local atlas resets. Nave flags
  continue onto the vestibule, organ chapel and sanctuary steps. Individual
  courses align between inserted CSG walls and modular structure. Real
  recessed mortar keeps high roughness; the narrow walked aisle is mildly
  burnished. The existing slate roof shader and separate outdoor-buttress
  ashlar stay untouched.
- Existing dressed stone finish now also wraps those 35 named window/portal
  frame surfaces. We did not change supplied meshes, their colliders, or
  rebuild bundled vendor scenes.
- Stained glass uses the resident Gothic normal/ORM, a rounded solder ridge,
  shallow sheet distortion, deliberate amber edging around rose petals, and
  lower-frequency detail that fades as it becomes subpixel. Lead stays opaque
  to shadow, glass partly transmits. The apparition crop, window variants,
  global tint/radiance and day/night lighting inputs remain intact. No added
  lights, passes or screen refraction.
- A texture comparison sheet is a **sample sheet**, not a game screenshot.

## Actual acceptance evidence

A fresh Godot 4.8 **CPU/headless** Low process loaded the true main world and
queried its West story pane over authenticated Runtime MCP. 49/49 checks
passed: 48 wall mesh bindings, 37 infill CSG bindings, 8 main floor meshes
and 8 collision-preserving floor/step CSGs, 32 glass and 53 trim bindings.
Both shader parameter lists contained the nine checked uniforms; texture
dimensions, dependencies, actor texture, matching wall scale, and old/new
material slot boundaries matched. Exit 0. No script, shader parse, resource
or RID error in this final process; a generic exit warning reported five
zero-reference RefCounted instances. This is not a measured native GPU leak.

Live editor MCP also found the new shader and 6 new imported images. Some
already-loaded editor resources returned the earlier material from cache;
the binding counts above come from a fresh game instance, not that cache.
The stock guarded Metal runtime A/B **did not launch**: macOS could not read
the foreground/Quartz owner metadata. No visual/FPS/Windows claim is made.
No gameplay, geometry, camera exposure, postprocessing or distant vista changes.
