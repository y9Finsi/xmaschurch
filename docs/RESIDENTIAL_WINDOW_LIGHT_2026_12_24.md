# Оконный свет: сдержанное локальное рассеивание

Scope: non-sanctuary light emitted/transmitted by windows. No global exposure, LUT, gameplay, collision, geometry, material atlas, background, or other practical fixture edits. The church's round and side stained-glass treatment is documented independently.

## Calibrated source changes

| Real source | Authored peak → new peak | Reach / optical volume | Reason |
|---|---:|---|---|
| Rectory kitchen, actual east pane | 2.12 → .94 (−56%) | spot 5.9 → 3.25m; air 2.75 → 1.90m; alpha cap .076 → .032 | Bright spot becomes broad low-specular daylight scatter, not a room flood. |
| Rectory bedroom, actual north pane | 2.65 → 1.02 (−62%) | spot 6.4 → 3.35m; air 2.70 → 1.95m; alpha cap .066 → .028 | Shorter, smoothly expanding window air; no duplicate forward+ fog illumination. |
| Domestic apartment in the dream (`dream_0.tscn`) | 2.35 → .46 (−80%) | spot 4.15 → 3.25m | Moon/overcast sky is much weaker than the nearby practical lamp and TV. Key starts 45mm into the room from actual pane center and points inward and down (local axis .92697,−.37368,.03303). |
| Dream kitchen (`ServiceRooms/Kitchen`) | .73 → .27 (−63%) | spot 3.35 → 2.65m; air 2.27 → 1.60m; alpha cap .067 → .025 | Actual glass and proxy start share the key's transform; no detached ray. |
| Dream stair landing (`Transom`) | .81 → .28 (−65%) | 5.08 → 3.65m | Light begins 95mm inside the true high transom, points inward and down; bulb remains the dominant source. |
| Dream shop window | .73 → .29 (−60%) | 5.4m omni → 2.8m outward, down-facing spot | On abandonment previous .51 is replaced with **0 / hidden**; existing facade/overhang practical remains. |
| Former Dream residential floating accent | .61 → 0, hidden | Former 7.4m omni | After imported-panel refit this source had no confirmed emitting pane, so it is disabled rather than guessed. Other street lights and the far plan remain as before. |
| Dream3 tower beside bottle | 4.6 → .42 (−91%) | 25m omni → 4m outward down-facing spot | Chosen from the actual amber pane transform list (fifth level, center bay), not a 3D point in the street. Normal continuous reveal controls it and turns it off on retreat. The large bottle highlights and porch lamp are independent, preserved. |

Rectory spot cones widen to 46–47°, range attenuation 1.85–1.86, angular edge attenuation ~1.5, specular .16–.17, softer shadow blur ~1.95. All altered physical keys retain authored shadows where present; window-only fog/alpha volumes are weaker and end gradually before the direct light. No camera-linked substitute or global exposure compensation. StageKit preview uses the same clear/unobstructed residential phase profile, since its snapshot does not contain early-Day2 weather and curtain progress. Dream1/2 red-room scenes do not have physical windows; stage keys preserved. The Day2 real sauna window is a view aperture without a separate window fixture; its internal practical lighting is out of this scope. The close apparition's restricted actor-layer .42 key is not a room window light and remains unchanged.

### Measured rectory phases in the live controller

| | Clear day | Evening | Night | Day2 overcast day | Day3 special night |
|---|---:|---:|---:|---:|---:|
| Kitchen | .9400 | .2256 | .0376 | .7332 | 0 |
| Bedroom | 1.0200 | .2652 | .0459 | .7956 | 0 |

Curtain correction: the old `yard_night_beats.gd` cached the authored daylight energy and later multiplied or restored that peak during the night sequence. The phase tween now controls unobstructed sky energy; the curtain separately controls transmission (1→.10 during close). At night, open .0459, halfway .025245, closed .00459, including restored save and phase retarget. This avoids resurrecting a daylight window during curtain movement/cleanup. Both rectory air proxies are invisible and their dust stopped at night. Day0 starts with evening levels instead of leaving authored day peak, Day4 daylight restored. Special Day3 night sky stops without altering its scripted practical lights.

## Verification

- Authenticated live Editor MCP `project.get_settings`, original main `resource.load`, and script checks on all changed scripts succeeded with no diagnostics.
- `tools/window_light_physics_probe.tscn`: **89/89 passed**, actual original main and four dream scenes loaded headless with authenticated Runtime MCP / Low-Dummy; live MCP node class/energy verification, source plane/direction, range/falloff, optical alignment, continuous phase tween, Day0–4 controller branches (not full story runs), curtain progress and saved restore, active/abandoned shop, and Dream3 light reveal through the existing QA exposure method. The probe confirmed the source transform was selected from the actual window geometry list; dummy renderer cannot read GPU MultiMesh transform buffers. No GPU capture while macOS's foreground/Quartz guard blocked previous launches. Verified numerical scene data, not a measured screen luminance or rendered shot. Process exit 0; existing retained-resource/dummy-renderer shutdown warnings remain (4 ObjectDB, 1 retained resource, 1 Dummy RID in this process).
- Additional actual Day1 `tools/day1_window_probe.tscn`: **88/90 on two runs**. All curtain operations (watched, missed, near/oblique and saved restore E) and curtain sleep enablement pass. The existing missed-visit route test did not re-arm when its input fixture teleported out of the bedroom, and its following no-sighting assertion failed. These assertions are on player/physics/state, not window light; the original game's pre-change baseline was not independently replayed and causal attribution remains unverified. No unrelated story/level logic changed. Numerical light contract passes separately.
- The former `tools/night_art_contract.gd` expected artificial kitchen values, now checks measured .94/.2256/.0376. This legacy overall suite remains distinguishable from the new dedicated test.

Only original checkout edited, no copies, asset downloads, commit, push or renderer/user focus takeover.
