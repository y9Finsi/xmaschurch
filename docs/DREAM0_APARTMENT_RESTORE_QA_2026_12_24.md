# Dream 0 — original apartment restored (24 Dec 2026)

User explicitly rejected physically fitting/replanning the apartment. The earlier unaccepted apartment experiment was rolled back without rolling back unrelated courtyard, hero building, or entrance work.

## Changes retained
- Original Apartment node is at (100, 0, 0), identity basis. All room geometry, actors, furniture, service corridor, bath, WC, kitchen, windows and established window proxy remain in their original authored arrangement.
- Restored the original scripted exit: after obtaining money, E plays the authored hall-door sound, fades to black for 0.40 s, enters the fifth-floor marker, restores outdoor set/camera, and fades in for 0.50 s. There is deliberately no physical connection from the staged apartment to the model.
- Restored original closed apartment doorway #58 on fifth-floor landing. Existing stair/lift mechanics, physical step ramp repairs, accessible original loggia, guard-rail, terracotta, intercom and canopy/lamp improvements are retained.
- Source shell restored the 4 author pane triangles cut for the rejected physical bedroom/kitchen connection. POSITION, NORMAL, UV and TANGENT were checked byte-for-byte against the normalized author source; shell 6411 → 6415 triangles. The authorized original fifth-floor balcony opening and canopy lift remain. Shell source MD5 1f83850afc681a575cbfb85794f97587 equals imported source-md5 after successful editor import.
- The unused experimental architecture script was removed from the game. Previous apartment, flow and test modifications were reverted only at their specific inserted code locations; other edits remain.

## Verification
- Genuine authenticated Godot 4.8 editor MCP, project_get_settings reports xmaschurch.
- Headless full story from actual Day 0 bed through the two Dream 0 branches: 18 stage transitions each, both outcomes through Day 1, all 89/89 morning checks each, and reload. Branch 0 uses stairs; branch 1 uses real E call and working lift. Both confirm the apartment is hidden after the fade, the player's entrance floor is y=11.484 and the original cash-door gating remains. Both exited 0.
- Architecture integration: 415/415 (zero failures), both chosen estate models and no third architecture; original visible window view exactly paired with physical exterior scenes. Exit 0.
- Actual Metal 4.0 Forward+ Apple M4 route, branch 1: complete Day 0 → Dream 0 → Day 1 89/89 + reload, game exit 0. Protected foreground guard exit 0; targetFocus=0 visibleTarget=0, no mouse warp. The separate visual audit also exited 0 and used authentic in-game viewport screenshots through Runtime MCP.
- Original apartment captured in five actual Metal viewpoints and actual cash interaction, all examined. Original door runtime position local (3.4,1.065,1.88), identity apartment basis, original WindowView and ServiceRooms/Passage active. See delivered original-apartment contact sheet.
- Known pre-existing engine warnings during full route: renderer null-decal in shared church scene, resource leaks during shutdown, and debugger unregister diagnostic. No script errors, assertions, or gameplay check failures.

No copies of the game; no commits/push. Source models retained. Minimum available disk during guarded GPU checks exceeded 9 GiB.
