# M1.10: a baked canyon with sloping, eroded rock walls

Owner change, 2026-12-09. Spec: [realistic canyon walls design](../superpowers/specs/2026-12-09-realistic-canyon-walls-design.md). It builds on [M1.9](m1-9-canyon-parts.md) and supersedes its ruling 1 (the map built on each client).

## Why

The Part canyon from M1.9 removed the popping, but the walls were smooth stepped boxes that looked man made. The owner asked for walls that look like real rock, and for a permanent map instead of one built at every start.

## What changed

| | Was (M1.9) | Now |
|---|---|---|
| Wall shape | Three flat vertical bands per side | A sloping, eroded face made of overlapping tilted slabs, with noise on the slope |
| Wall colour | One Sandstone colour | Eight Sandstone colour layers by world height (dark low, light high), with a small shade variation |
| Rim | Square edge | A level wedge lip on the plateau, just outside the rim |
| Where the map exists | Built by each client at start | Baked once by `lune run scripts/bake-map` into `assets/maps/Canyon.rbxm`; Rojo places it at `Workspace.Map` |
| Test range | `TestArea` map and the `SelectedMap` switch | Removed. The canyon is the only map |
| Part budget | 8,000 | 30,000 |

## Owner decisions

- Parts, not Terrain (M1.9).
- A permanent baked map in Parts.
- Sloping, eroded walls from overlapping slabs (option 2 of the three offered).
- The old test range is removed.

## Builder's calls

1. **Part budget 30,000.** Baking removes the cost of creating parts at start; what remains is rendering. If the frame rate drops, lower the density in `CanyonConfig.geometry` and re-bake.
2. **A watertight backing core.** The large boxes from M1.9 stay (moved outward) behind the slabs, so the rock cannot have see-through gaps. Each slab is also thick enough (plus 20 m) to reach the core on its own, because gaps appeared behind convex kinks otherwise.
3. **Colour layers by world height**, 40 m thick, so they line up along the route and across both walls. Eight tones rather than the six in the plan: the plateau is 300 m, so six would have left the top 100 m one flat colour.
4. **Material stays Sandstone.** If its distance texture fade is distracting in the playtest, the fallback is SmoothPlastic with the colour layers only.
5. **Rim lip is a berm on top of the plateau** (12 m wide, 6 m tall, 1 m embedded), not a cut into the wall. A lip added inside the wall could create an overhang.
6. **Finer spans and a gentler bulge than first planned**: rock spans 20 m, 4 chords per wall, bulge 15 m with a 200 m wavelength along the route. The watertight test needed this at the start of bends.
7. **Wedge parts**: the bake turns a wedge so that its X is the route direction and its Z points away from the canyon (a Roblox wedge is tall at its back). This is the one thing that cannot be checked without Studio.
8. **Test scope**: the colour and lip tests are small and check only that banding exists and gets lighter with height, and that lips rest on the plateau. The spec asked for no look tests; these are cheap and were in the plan.

## Measured

- 20,365 parts: Floor 813, Core 4,878, Rock 11,688, Rock wedges 2,922, Ground 64.
- `Canyon.rbxm`: 721,189 bytes (0.69 MB). Re-baking gives a byte-identical file.
- Whole test suite: 287 tests, about 15 s.

## Verified

- `lune run tests/run`: 287 passed, 0 failed. This includes the corridor guarantee along the whole route (0.5 m sideways, 1 m vertically), on a synthetic 6% climb and in a 700 m hairpin; a watertight check behind the surface; determinism; the part budget; and a **drift check** that reads the committed `Canyon.rbxm` and fails with "baked canyon is out of date: run lune run scripts/bake-map" if it no longer matches the generator.
- Deliberate bugs that the tests caught: noise pushing the rock inward, the core omitted, the convex-kink extension removed, a changed bend span without re-baking, and a wrong wedge orientation baked.
- `stylua --check`, `selene` (0 warnings) and `rojo build -o build/m1.rbxl` pass. The built place has exactly one `Map` folder with 20,365 parts and both start attributes as Vector3.
- **Not verified:** `luau-analyze` was not run (it could not be downloaded here). Nothing has run in Studio: the look, the wedge direction and the frame rate are all for the playtest.
- **Known gap:** nothing pins the small inward push on the inside of bends (`sagittaMeters`). It matters by under 0.3 m at the floor edge on the tightest allowed bend, inside the 1 m vertical tolerance.

## Working with the baked map

- **Re-bake after any change** to the route, the seed or the rock settings: `lune run scripts/bake-map`. The drift test fails until you do.
- **Git can't show map diffs.** `.rbxm` is binary. The generator code stays readable.
- **Hand edits in Studio are overwritten** by the next bake.

## Files for you to delete

`src/client/Maps/` (`CanyonMap.luau`, `MapLoader.client.luau`, `TestArea.luau`) and the older `src/server/Maps/CanyonTerrain.luau` and `src/server/TestArea.luau`.

## Playtest

0. Open `build/m1.rbxl` in Studio **without pressing Play**. The canyon is visible and selectable under Workspace → Map.
1. Press Play. The map is already there when the game starts, with no build delay.
2. Walls look like rock: a broad slope with ledges that come and go, no repeating pattern, no obvious stairs.
3. Colour layers line up along the canyon and between the two walls.
4. The canyon feels as wide as before when flying it. Nothing sticks into your line.
5. Fly low along the walls and hit one: you crash where the wall visibly is, and never pass through.
6. Look at the rim from above: the lip should rise gently away from the canyon, not hang over it.
7. Check the frame rate in the canyon (Shift+F5), and say if it drops.

## Update, 2026-12-09: the canyon floor is a river

Owner decision. This overrides the canyon-walls plan's constraint that the flat Sand floor would not change. A first try (Ground material with patchy shading) looked too dark and was reverted.

- **Floor parts** are now deep blue-green (RGB 38, 92, 108) **Glass** with **Reflectance 0.3**, so they pick up the sky like water. Nothing else about the floor changed: same shape, same parts (20,365 in total) and still solid, so hitting the water is a crash.
- **Why not real water:** Roblox's animated water exists only in Terrain. The map is Parts by owner decision (M1.9), and a baked `.rbxm` can't hold Terrain. So this water has no waves or ripples.
- **The floor follows the route's gentle climbs and dips** (up to 6%), so the river visibly slopes in places, like rapids.
- **Not verified:** the look in Studio. Tuning is two numbers: the floor colour in `CanyonConfig` and `REFLECTANCE.Floor` in `scripts/bake-map.luau`, then a re-bake.
- **Animated ripples (owner request, same day):** based on a Creator Store water model the owner supplied (inspected: one harmless frame-cycling script, not used as is).
  - Each floor part now has one `Texture` named `WaterRipples` on its top face. It uses Roblox's built-in terrain-water ripple images (`rbxasset://textures/water/normal_01.dds` to `normal_25.dds`, so no upload is needed), tinted black at 50% transparency and tiled every 30 studs.
  - The new client script `src/client/World/WaterAnimator.client.luau` cycles all 813 textures through the 25 frames at 20 frames per second, and scrolls them along each part at 3 studs per second so the river flows.
  - The settings live in `src/shared/WaterRipples.luau`, shared by the bake and the animator.
  - **Verified headless:** the built place has 813 floor parts, each with a ripple texture on its top face, plus the animator script.
  - **Not verified:** the look, the flow direction (if it runs uphill against the route, flip the sign in `flowOffsetStuds`), and the frame-rate cost of 813 texture updates 20 times per second.
- **Revised after playtest (same day): frozen, large, continuous ripples.** The owner said the water looked like one square repeated, and the animation didn't matter.
  - Animation removed (`WaterAnimator` deleted). The ripple texture is one fixed frame (`normal_01.dds`).
  - The tile is now 240 studs, wider than the 180 m river (was 30).
  - Each floor part's texture is offset by the world position of its face corner, so the pattern carries on across part boundaries instead of restarting every 20 m. That restarting was the main cause of the blocky look.
  - **Owner asked for random rotation or flips per part.** Not built: Roblox `Texture` has no rotation or flip property, and per-part changes would put a hard seam every 20 m. Raised with the owner.
  - **Not verified:** Roblox's texture origin and axis directions on a Top face can't be checked headless. If seams still show every 20 m on straights, flip `TEXTURE_U_ALIGNMENT_SIGN` or `TEXTURE_V_ALIGNMENT_SIGN` in `scripts/bake-map.luau` and re-bake. Small seams on bends are expected, because the parts turn there.
- **Fix (same day): gaps between the water and the wall base.**
  - The rock surface is only ever pushed outward (by up to 15 m of bulge), but the floor stopped at the 90 m corridor edge. Where a wall bulged out at water level, a strip of lower rock showed between the water's edge and the wall. It was there with the sand floor too, but blue water made it obvious.
  - The floor now reaches 90 + 15 + 10 = 115 m each side (new `floorUnderWallMeters = 10`), so the water runs under the wall base everywhere. This is below the water surface, so the flying corridor is unchanged.
  - New test, "the water meets the wall base with no hole": at every 40 m along the course and in the hairpin, it finds where the wall starts just above the water and requires water from the centre line to 2 m past that point.
  - With the old floor width the test fails, at 92 m across with the wall base at 90.5 m. With the fix it passes. All 298 tests pass and the map is re-baked (still 20,365 parts).
