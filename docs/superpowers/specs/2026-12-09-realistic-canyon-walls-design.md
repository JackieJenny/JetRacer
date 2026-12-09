# Realistic canyon walls: design

Owner request, 2026-12-09. Builds on `docs/decisions/m1-9-canyon-parts.md` (the canyon is built from Parts on each client).

## Intent

The canyon looks man-made. The walls are flat sheets, and the three stepped tiers read as clean right-angled stairs. The owner wants the walls to look like real rock: rough on the surface, and a broad eroded slope instead of stairs. Gameplay and the route do not change.

## Goals

1. **A sloping wall in place of the three stairs.** Each side is a steep slope from the floor edge to the rim, made of overlapping tilted slabs and wedges.
2. **Natural variation along the route.** Ledges, overhang-free bulges and recesses come and go, driven by smooth noise so neighbouring pieces line up. Nothing repeats visibly.
3. **Layered rock colour.** Sedimentary-style colour bands tied to world height, so layers line up along the whole canyon, plus small per-slab variation and darker streaks.
4. **No popping.** Parts only. No terrain, no meshes.
5. **A permanent, baked map.** The canyon is generated once and saved as a file in the repo. It is part of the place, so it is there in Studio edit mode and loads with the game, not built by a script on every run.

## Non-goals

- The floor stays flat Sand. The plateau top and the grass ground stay flat. Surroundings (hills, trees, boulders, a stream) are a later request.
- No change to the route, the seed, the floor profile or the flying corridor.
- No terrain and no MeshParts or EditableMesh.

## Anti-goals (a failure even if it looks good)

- **A jet passing through a wall.** The surface must be watertight: no gap anywhere between the corridor and solid rock behind it.
- **A narrower canyon.** Roughness must never push rock into the flying corridor.
- **A map that has drifted from its generator.** If the route or the rock settings change and nobody re-bakes, the game must fail a test, not quietly ship the old map.

## Constraints

- Corridor guarantee: at every height, the wall surface lies at or outside the current stepped canyon (half-width 90 m from the floor up to 40% of the depth, 130 m up to 75%, 180 m above). The slope passes through the current stair corners, then continues outward to the rim.
- Deterministic: the same route gives the same rock on every client. Noise is a pure function of position along the route and height. No `math.random`, no wall-clock time.
- Geometry stays in pure shared code (`CanyonGeometry`), unit tested with Lune. It stays the source of truth: the baked file is its output, never edited by hand.
- The bake runs in Lune (`lune run bake-map`), using Lune's Roblox library to create Parts and write a model file. It writes `assets/maps/Canyon.rbxm`, and `default.project.json` places it at `Workspace.Map`, keeping the air-start attributes that the client already reads through `MapContract`.
- Collision and proximity rays use the same Parts, so tilted slabs and wedges must work with Spherecast and Raycast as they are.
- Project rules in `CLAUDE.md` apply: no comments, strict types, StyLua, Selene, tests only for costly-if-broken behaviour.

## Approaches considered

| | What | Trade-off | Outcome |
|---|---|---|---|
| 1. Roughen the stairs | Many narrow slabs with random push, tilt and height | Simple, but the stairs still read as man-made | Not chosen |
| 2. Sloping eroded wall from Parts | Continuous slope of overlapping tilted slabs and wedges, with noise and colour layers | Many more parts (estimated 15,000 to 25,000); needs a higher part budget and a load-time check | **Chosen by the owner** |
| 3. A generated mesh | One smooth noisy surface | Best look, but depends on an API not yet used here, cannot be verified headlessly, and meshes change detail with distance | Not chosen |

## Decided

- Approach 2, Parts only.
- Roughness only moves rock outward from the corridor, never inward.
- **The map is baked into the repo, not built at runtime.** This replaces the m1-9 ruling that each client builds the canyon on startup.

## Checked before writing this (headless, throwaway test)

- Lune built 25,000 Parts and wrote them as a model file in about 0.4 s. The file is **0.7 MB**.
- Rojo built a place from it. The `Map` folder, all 25,000 parts, their size, material and anchoring, and the two air-start attributes came through intact.
- **Not checked:** opening the file in Studio, and how the place loads in a live game. The builder must do both and report.

## Drawbacks of baking (owner knows these)

- **Re-bake after any change.** The route, the seed or the rock settings do nothing until `lune run bake-map` is run again. A test guards this (see below).
- **Git can't show map diffs.** `.rbxm` is binary, so git shows only that the file changed. The generator code stays readable.
- **Hand edits in Studio are overwritten** by the next bake. The generator owns the canyon.

## My calls (builder's calls, owner to check)

1. **Part budget goes from 8,000 to 30,000.** The test still fails above it. With baking, the cost is no longer creating parts at load (the file is under 1 MB). What remains is rendering them, especially on weak devices. The builder checks the frame rate in the canyon in Studio, and lowers the density if it drops.
2. **A solid backing layer behind the visible slabs.** The existing large boxes, moved outward, form the watertight core. The slabs sit on top for the look. This keeps the no-gap guarantee simple, and a test probes for it.
3. **Material stays Sandstone** with the new colour layers. Roblox fades the texture of detailed materials with distance, so if that fade is distracting in the playtest, the fallback is SmoothPlastic with colour banding only.
4. **Colour bands are by world height** (about six tones, darker low), so they line up between spans and across both walls.

## Removed (owner decision)

The old pillar-and-canyon test range is removed: `src/client/Maps/TestArea.luau`, the `SelectedMap` switch, `MapLoader.client.luau`, and the runtime `CanyonMap.luau` builder. The baked canyon is the only map. The builder checks that nothing else still refers to them, and the owner deletes the old files that the builder cannot delete on the owner's computer.

## What's left to the builder

- Slope profile shape (convexity), slab and wedge sizes and overlap, noise scales and amplitudes, the exact palette, and span lengths.
- How the bake script and any shared box-to-Part code are organised.
- Tests, kept to what is costly if broken: the corridor guarantee over the whole route (including the 700 m hairpin case), watertightness behind the surface, determinism of the geometry, the part budget, and **a drift check** that reads the committed `Canyon.rbxm` and fails if it doesn't match what the generator produces now. No tests for colours or looks; the playtest checks those.
- Removing the old runtime map code (see "Removed" above), including the `SelectedMap` attribute in `default.project.json`.

## Playtest checklist (owner)

0. Open `build/m1.rbxl` in Studio **without pressing Play**. The canyon is visible and selectable under Workspace → Map.
1. Press Play. The map is already there when the game starts, with no build delay.
2. Walls look like rock: a broad slope with ledges that come and go, no repeating pattern, no obvious stairs.
3. Colour layers line up along the canyon and between the two walls.
4. The canyon feels exactly as wide as before when flying it. Nothing sticks into your line.
5. Fly low along the walls and hit one: you crash where the wall visibly is, and never pass through.
6. Check the frame rate in the canyon, and say if it drops.
