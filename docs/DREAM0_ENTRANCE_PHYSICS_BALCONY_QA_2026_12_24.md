# Dream 0 entrance — P0/P1/P2 geometry and QA, 2026-12-24

All dimensions use metres in `Yard/Residential/Entrance` local space; world origin is (16, 0, 98.87). Floor pitch 2.553; first floor walking height 1.272; fifth 11.484. Original project only. This document distinguishes measured source geometry, implemented colliders, and actual tested behaviour.

## P0: Exterior stair and porch platform

Original mrsanya source geometry measured by triangle ray:
| Local z | Physical visible tread top y |
|---|---:|
| -3.135…-2.835 | 0.272 |
| -2.830…-2.530 | 0.574 |
| -2.525…-2.200 | 0.872 |
| -2.195…0 | 1.149 |

Old collision ramp was incorrectly extended to the door over the entire 3.02 m path. At z=-2.2, visible platform y=1.149 while the old collider was about y=.37. New traversable 1.42 m wide ramp starts z=-3.285,y=.02 and ends z=-2.05,y=1.149 (42.4° incline); a separate horizontal collision joins to z=-.12, y=1.149. The actual visible original steps and platform are retained. The short indoor threshold remains z=-.12…+.82, y=1.149…1.272. No jump required.

Local actual-size capsule test (radius .31, height1.75, floor max angle52°) upward sampled feet y=.337/.609/.898 at tread centres; on the actual upper platform y=1.147881 at z=-1.565 and -.282. Reached indoor y1.273317, returned to ground y.000881. Actual game player (input and interaction) also traversed the exit in both branches.

## P1: Internal stairs

Each original visual flight is 1.40 m wide, total z run3.00 m and rise1.2765 m, with 8 risers of .15956 m at .30m spacing and a .60m terminal top tread. First .15 m stays flat, then 2.40m centred smooth physical ramp, then final .45m flat; width1.38m. Both directions use the same local `_stair_tread_collision`, maintaining the original authored treads/rail geometry and approximately half-rise maximum nominal height mismatch. 
- Right lane x=-1.05, z1.75→4.75, y=floor→floor+1.2765.
- Left lane x=-2.65, z4.75→1.75, y=floor+1.2765→floor+2.553.
- Half landing x[-3.35,-.35], z4.75…6.25.
- Existing five-floor lift, all lobby doors, threshold, upper gate preserved.
- Capsule reaches the actual upper gate at y14.03426,z2.05125 and stops against its physical collider, not against a missing stair or an invisible floor hole.

## P2: Fifth-floor original balcony

Actual source loggia deck: x1.680…5.476, z-.144…1.356, y11.486. Authentic extracted door uses author UV atlas, source real opening x3.5392…4.2835, plane z1.5328, y11.6561…13.6018; no facade window or external wall reconstructed. Original railing/parapet top y12.530; sides and rear are actual source geometry. 
- Fifth shared gallery only extends right to x4.50, matching ceiling slab above. The right decorative apartment facade #60 moves to actual gallery edge, #59 retained beside the new balcony opening.
- True `BalconyDoor` uses ray-E, moving door collider and exact original leaf. Hinge at (3.5392,11.6561,1.5328), opens inward −1.60 rad. The door child has transform (-6.2342,-11.6561,3.1252), yaw π, scale (1,1.25,1), preserving source placement.
- Door threshold interpolates between real deck at y11.486, sill y11.6561, gallery floor y11.484. No warp or jump needed.
- Physical deck collision, original concrete parapet, side and rear colliders. Actual player could jump over the original 1.044m concrete parapet from the raised sill; added a visible thin metal top rail with five short matching supports, total height1.36m, and actual rail collision (no invisible overhead barrier).
- Real shared landing route local (−2.65,11.50,1)→(.8,11.484,1)→(.8,11.484,2.14)→(2.85,11.484,2.14)→(3.911,11.484,2.14). Aim at door leaf centre and E. Enter through x3.911,z1.25→.70; both x2.16 and x5.0 accessible on deck. Return around physically opened leaf via x3.911,z2.69→x2.85,z2.69→z2.14, then shared landing. This is a geometric detour around actual swinging leaf, not a blocked evacuation route.
- Fifth-floor left hero apartment connector aperture created at x−3.35, z.43…1.47, h2.14, y11.484, two side masonry segments and lintel; the apartment agent owns actual connecting floor and door. Other floors retain decorative doors. Do not treat this aperture as an independently completed connected apartment until integration is tested.

### Actual player proof

All below use real Game scene, player input and ray where applicable (not camera warps for physical evidence):
- P1 physical 4-floor stair route `/tmp/xc_d0v7-p1-full_stairs_player.log`: `ACTUAL_PLAYER_STAIRS_FULL_OK` (door open and stairwell exited).
- P1 real call/ride lift `/tmp/xc_d0v7-p1-full_lift_tallinn.log`: ray hits LiftCall5 and CabinFloorOne, moving cab returns to y1.272177, player control restored, true outer door exit; `RAY_LIFT_FULL_OK`.
- P0 upward/downward physical capsule `/tmp/xc_d0v7-p0-platform.log`; complete four-floor capsule, upper gate, right apartments gallery tests: `/tmp/xc_d0v7-p1-full_stair_physics.log`, `/tmp/xc_d0v7-p1-top_gate.log`, `/tmp/xc_d0v7-p1-right_gallery.log`.
- P2 actual balcony `/tmp/xc_d0v7-p2-balcony-rail-full.log`: ray physically hits BalconyDoor, door opens, deck walked end-to-end at y11.486; walking into rail stops z.3654. Jump from raised sill peak y12.6605 stopped at z.3639 and returned to balcony floor. Additional jumps x2.16/x4.98 stop z.4709/.3639, no fall. Complete return to gallery `BALCONY_ROUNDTRIP_OK`.
- Existing project known ObjectDB/resource cleanup warnings occur on some harness quit; walking and interaction scripts report their explicit success markers before exit. They are not new gameplay errors.

## Raised porch / lighting

Author canopy underside raised .15 m to y3.4919, support tops .15 m, bottom remains original (geometry by source agent). Matching terracotta wall height2.343m (28 rows), lintel .243m (3 rows), existing intercom/ceramic size maintained. Existing lamp real model/light now x1.06, base y1.23,z-.15 above the existing intercom, same light .58 energy; no duplicate. Entrance label centred y3.37.

## Guarded live GPU visual evidence

`/tmp/xc_d0v7-balcony-porch/proof-sheet.jpg`, six 960×540 Metal frames: closed balcony door, actual open door, skyline from physical balcony, balcony side, actual sightline back into hall, exterior raised porch. Personally inspected; the source balcony, visible added metal rail, actual opened leaf and street-level porch all present. Guard game_exit=0 / foreground_exit=0, 579 focus samples, 290 window samples, no target activation/focus/window visibility. Minimum disk 5.054GiB, no project duplicate. Snapshot before final Apartment joining work; final integrated QA should retest once the apartment agent completes connection.

Live original Godot editor MCP authenticated before P0/P1/P2 changes at port6551; Runtime MCP used in the guarded live screenshot pass at port51068. No changes to global lighting or exterior estate asset topology by this entrance agent aside from the approved porch local changes and the visible safety rail.
