# Realistic Canyon Walls Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the stepped, flat canyon walls with a sloping, layered rock wall built from Parts, baked once into `assets/maps/Canyon.rbxm` and loaded with the place.

**Architecture:** `CanyonGeometry` (pure, shared) turns the route into boxes: ground, floor, a hidden solid backing core and the visible rock slabs, with smooth deterministic noise and height-based colour bands. A Lune script bakes those boxes into a model file that Rojo places at `Workspace.Map`. The runtime map builders are removed.

**Tech Stack:** Luau, Lune 0.11.2 (including `@lune/roblox`), Rojo 7.7.1, StyLua, Selene.

**Spec:** `docs/superpowers/specs/2026-12-09-realistic-canyon-walls-design.md`

## Global Constraints

- Corridor guarantee: at every height the wall surface lies at or outside the current stepped canyon (half-width 90 m from the floor up to 40% of the depth, 130 m up to 75%, 180 m above), within 0.5 m laterally and 1 m vertically (the tolerance from `docs/decisions/m1-9-canyon-parts.md`). Roughness only moves rock outward.
- Watertight: no gap anywhere between the corridor and solid rock behind it.
- Deterministic: noise is a pure function of position along the route and height. No `math.random`, no wall-clock time.
- Part budget: 30,000 (a test fails above it).
- Parts only. No terrain, MeshParts or EditableMesh. Material stays Sandstone, with SmoothPlastic and colour banding as the fallback if the texture fade distracts.
- Route, seed, floor profile, flat Sand floor, flat plateau top and flat Grass ground do not change.
- `CLAUDE.md` rules apply: no comments, `--!strict`, StyLua, Selene with 0 warnings, tests only for behaviour that is costly if broken. Verification before "done": `stylua --check src`, `selene src`, `lune run tests/run`, `rojo build -o build/m1.rbxl`.
- The agent has no shell on the owner's computer. "Hand over" means writing the task's files to the owner's repo with `device_commit_files`. The owner commits, and deletes removed files.

## Review Focus

1. Two passes of the route within 700 m of each other (rim clipping): the existing hairpin test, run against the new geometry (Task 2).
2. The steepest floor gradient (6%): pitched slabs must still clear the corridor, so the corridor test covers the whole route and also a synthetic 6% climb (Task 2).
3. A baked file that no longer matches the generator: the drift test fails and says to run `lune run scripts/bake-map` (Task 5).
4. Float32 rounding on parts 8,000 m from the origin: the drift test uses a 0.01 m tolerance (Task 5).
5. Exactly one `Map` folder, with both air-start attributes, in the built place: a headless read of the Rojo output (Task 4).

## File Structure

- Create `src/shared/Course/ValueNoise.luau`: smooth deterministic 2D noise.
- Modify `src/shared/Course/CanyonGeometry.luau`: the box generator (ground, floor, core, rock), colours, `axes`, `airStart`.
- Modify `src/shared/Course/CanyonConfig.luau`: new geometry fields.
- Create `scripts/bake-map.luau`: boxes to Parts to `assets/maps/Canyon.rbxm`.
- Create `assets/maps/Canyon.rbxm` (generated).
- Modify `default.project.json`, `src/shared/MapContract.luau`.
- Remove `src/client/Maps/` (`CanyonMap.luau`, `MapLoader.client.luau`, `TestArea.luau`).
- Tests: `tests/shared/ValueNoise.spec.luau`, `tests/shared/CanyonGeometry.spec.luau` (rewritten), `tests/shared/BakedCanyon.spec.luau`.
- Docs: `docs/decisions/m1-10-baked-rock-canyon.md`, edits to `m1-9-canyon-parts.md` and any doc that mentions the removed files.

---

### Task 1: Deterministic noise

**Files:** Create `src/shared/Course/ValueNoise.luau`, `tests/shared/ValueNoise.spec.luau`.

**Interfaces:**
- Produces: `ValueNoise.sample(seed: number, x: number, y: number): number`. Smooth, in [-1, 1], defined for any finite inputs, identical across calls.

- [x] **Step 1: Write the failing tests** (`require("../../src/shared/Course/ValueNoise")`):
  - `same inputs give the same value`: `sample(7, 12.5, 3.25)` called twice is equal, and differs from `sample(8, 12.5, 3.25)`.
  - `values stay within -1 and 1 over a 200 x 200 grid at 0.37 spacing`.
  - `nearby points give nearby values`: for 1,000 points, `|sample(s, x, y) - sample(s, x + 0.01, y)| < 0.05`.
  - `negative and large coordinates work`: finite results at (-5000.5, 3) and (123456.7, -0.2).
- [x] **Step 2:** `lune run tests/run`. Expected: FAIL (module missing).
- [x] **Step 3:** Implement with an integer hash of the lattice corner and the seed, and smoothstep interpolation between the four corners. No `math.random`.
- [x] **Step 4:** `lune run tests/run`. Expected: all pass.
- [x] **Step 5:** Hand over (suggested commit: `feat(course): deterministic value noise`).

### Task 2: Sloping rock geometry with backing core

**Files:** Modify `CanyonGeometry.luau`, `CanyonConfig.luau`; rewrite `tests/shared/CanyonGeometry.spec.luau`.

**Interfaces:**
- Consumes: `ValueNoise.sample`, `CanyonLayout` (unchanged).
- Produces (types in `CanyonGeometry`):
  - `Surface = "Ground" | "Floor" | "Core" | "Rock"`, `Shape = "Block" | "Wedge"`, `Color = { red: number, green: number, blue: number }` (0 to 255).
  - `Box` gains `rollRadians: number`, `shape: Shape`, `color: Color` (existing fields stay).
  - `CanyonGeometry.axes(box: Box): { right: Vec3.Vec3, up: Vec3.Vec3, look: Vec3.Vec3 }`: world unit vectors of the box's width, height and length axes (heading about Y, then pitch along the route, then roll about the route axis).
  - `CanyonGeometry.airStart(layout: CanyonLayout.Layout): { x: number, y: number, z: number, headingRadians: number }` in meters, the position `CanyonMap` computes today.
  - `CanyonGeometry.boxes(layout, config): { Box }` (same signature).
- `GeometryConfig` gains these fields, with starting values to tune: `profileHeightFractions = { 0, 0.2, 0.4, 0.55, 0.75, 0.9, 1 }` (must include 0.4 and 0.75), `rimHalfWidthMeters = 215`, `noiseSeed = 5150`, `bulgeAmplitudeMeters = 25`, `noiseWavelengthAlongMeters = 120`, `noiseWavelengthUpMeters = 60`, `straightSpanMeters = 40`, `bendSpanMeters = 24`, `coreOverlapMeters = 2`. The `tiers` stay: they define the corridor envelope.

- [x] **Step 1: Write the failing tests** (keep the existing helpers `buildGrid`, `probeAt` and the hairpin layout, replace `contains` with one built on `CanyonGeometry.axes`, and treat `Wedge` boxes by their bounding box for the corridor test and as not solid for the watertight test):
  - `axes match hand-computed values`: heading 0, pitch 0, roll 0 gives right (0,0,1), up (0,1,0), look (1,0,0); heading π/2 gives right (-1,0,0); roll π/2 swaps up and right. Independent of `axes` code.
  - `the corridor stays open`: every 10 m along the route (and on a synthetic straight 3 km climb at a 6% floor gradient), for 8 heights between the floor and the plateau and both sides, a probe at `envelope(height) - 0.5` m lateral is open air. Within 1 m of a step height, use the narrower half-width.
  - `the rock is watertight`: every 40 m along the route and the hairpin, for the same heights and both sides, walking outward in 2 m steps from the corridor edge to `tiers[#tiers].halfWidthMeters + 60`, the probes read open and then solid, never open after solid.
  - `two passes 700 m apart` (existing hairpin test): corridor open, walls solid, and the plateau between the passes solid.
  - `ground covers the map area with its top at zero` (existing, with the `Ground` surface).
  - `box count is within the budget`: `#boxes <= 30000`, and every size is above zero and at most 2048.
  - `the geometry is deterministic`: two calls give identical boxes (all numeric fields and colours).
  Keep the whole suite under about 20 s: reduce station spacing or heights if needed.
- [x] **Step 2:** `lune run tests/run`. Expected: FAIL.
- [x] **Step 3:** Implement in `CanyonGeometry.luau`:
  - **Profile.** A monotone lateral offset at each profile fraction, passing through the stair corners (90 m at 0, 130 m at 0.4, 180 m at 0.75) and reaching `rimHalfWidthMeters` at 1. Add `bulgeAmplitudeMeters * max(0, noise)`, sampled at the span centre by `ValueNoise.sample(noiseSeed + side, distanceAlongRoute / noiseWavelengthAlongMeters, height / noiseWavelengthUpMeters)`. Noise is never negative, so rock only moves outward.
  - **Rock slabs.** One tilted block per profile chord per side per span, roll set from the chord slope, inner face on the chord. On the inside of a bend, push the face outward by the sagitta (`(span / 2)^2 * curvature / 2`) so it clears the corridor at the span ends. Slabs extend back to overlap the core by `coreOverlapMeters`.
  - **Core.** The existing large boxes, one per chord band, with the inner face at the largest surface offset in that band, clipped against neighbouring passes with the existing `clearedOuterMeters` logic. The floor and ground logic is unchanged. Surface colours stay flat constants per surface for now.
- [x] **Step 4:** `lune run tests/run`. Expected: all pass. Also run each new test with one deliberate bug (noise made negative, sagitta removed, core omitted) and confirm it fails.
- [x] **Step 5:** Hand over (suggested commit: `feat(course): sloping rock wall geometry with backing core`).

### Task 3: Rock colour layers and rim lip

**Files:** Modify `CanyonGeometry.luau`, `CanyonConfig.luau`; extend `tests/shared/CanyonGeometry.spec.luau`.

**Interfaces:**
- Consumes: Task 2's `Box`, `Color`, `Shape`.
- `GeometryConfig` gains `strataColors: { Color }` (about six tones from dark at the bottom to light at the top, starting palette near RGB (137, 90, 71) Sandstone), `strataThicknessMeters = 40`, `shadeVariationFraction = 0.06`.

- [x] **Step 1: Failing test:** extend `the geometry is deterministic` to cover that at least 3 distinct colours and at least one `Wedge` shape appear in `Rock` boxes. Expected: FAIL.
- [x] **Step 2: Implement.** Rock slab colour is `strataColors[band]` where `band = floor(worldHeightMeters / strataThicknessMeters) + 1` clamped, so layers line up along the route and across both sides, then a small per-slab brightness change from noise. Add one `Wedge` per span per side as a rim lip between the top chord and the flat plateau (rounds the edge). The corridor test already treats wedges conservatively.
- [x] **Step 3:** `lune run tests/run`; confirm the corridor and watertight tests still pass and the box count is within 30,000.
- [x] **Step 4:** Hand over (suggested commit: `feat(course): strata colour bands and rim lip`).

### Task 4: Bake script, Rojo wiring and removal of runtime builders

**Files:** Create `scripts/bake-map.luau`, `assets/maps/Canyon.rbxm` (generated); modify `default.project.json`, `src/shared/MapContract.luau`; remove `src/client/Maps/`.

**Interfaces:**
- Consumes: `CanyonGeometry.boxes`, `axes`, `airStart`, `CanyonConfig`, `Units`, `MapContract`.
- Produces: `lune run scripts/bake-map` writes `assets/maps/Canyon.rbxm`: a `Folder` named `MapContract.FOLDER_NAME` with attributes `AIR_START_POSITION_ATTRIBUTE` (Vector3, studs) and `AIR_START_LOOK_ATTRIBUTE` (Vector3), holding one anchored Part per box (`WedgePart` for `Wedge`), named after its surface, `CanTouch = false`, with Material and Color set.

- [x] **Step 1: Check what refers to the files being removed:** `grep -rn "CanyonMap\|MapLoader\|TestArea\|SELECTED_MAP\|SelectedMap" src tests docs default.project.json`. Expected: only the files being removed, `MapContract`, `default.project.json` and docs (handled in Task 5).
- [x] **Step 2: Implement the script** following the `@lune/*` untyped-require pattern in `tests/run.luau`. Take Roblox datatypes from `roblox.Vector3`, `roblox.CFrame`, `roblox.Color3` and `roblox.Enum` (they are not globals). Convert meters to studs with `Units`, and build each CFrame with `fromMatrix` from `CanyonGeometry.axes`. Run it.
- [x] **Step 3:** Remove `SELECTED_MAP_ATTRIBUTE` from `MapContract`. In `default.project.json`, add `"Map": { "$path": "assets/maps/Canyon.rbxm" }` under `Workspace` and delete the `$attributes.SelectedMap` entry. Delete `src/client/Maps/`. (The owner deletes the old files on their computer.)
- [x] **Step 4: Verify.** `stylua --check src scripts`, `selene src`, `lune run tests/run`, `rojo build -o build/m1.rbxl`. Then read the built place with a throwaway Lune script and confirm exactly one `Map` folder under `Workspace`, its child count equals `#CanyonGeometry.boxes(...)`, and both attributes are Vector3. Expected: matches. Delete the throwaway script.
- [x] **Step 5:** Hand over (suggested commit: `feat(course): bake the canyon into the place; remove runtime map builders`).

### Task 5: Drift check, decision doc and final verification

**Files:** Create `tests/shared/BakedCanyon.spec.luau`, `docs/decisions/m1-10-baked-rock-canyon.md`; modify `docs/decisions/m1-9-canyon-parts.md` and any doc found by the Task 4 grep.

- [x] **Step 1: Write the failing test** (reads `assets/maps/Canyon.rbxm` with `@lune/fs` and `@lune/roblox` `deserializeModel`; use the untyped-require pattern):
  - `the baked canyon matches the generator`: the part count equals `#CanyonGeometry.boxes(...)`; for every box, the baked Part has the same surface name, a size within 0.01 stud and a centre within 0.01 stud; a point at the box centre plus 40% of each half-size along `axes` lies inside the baked Part (`CFrame:PointToObjectSpace`); both attributes equal `CanyonGeometry.airStart` converted to studs.
  - On a mismatch, the failure message reads `baked canyon is out of date: run lune run scripts/bake-map`.
- [x] **Step 2:** Temporarily move the baked file aside and run `lune run tests/run`. Expected: FAIL with that message. Restore the file and run again. Expected: PASS.
- [x] **Step 3:** Mutation check: change `bendSpanMeters` in the config without re-baking. Expected: the drift test fails. Revert.
- [x] **Step 4:** Write `m1-10-baked-rock-canyon.md` in the style of `m1-9-canyon-parts.md`: what changed, the owner decisions (Parts, baked, test range removed), the builder's calls (30,000 budget, backing core, strata by world height, Sandstone) and anything that deviated from the spec, the box count and file size measured, what was verified and what was not, the playtest checklist from the spec. Mark ruling 1 of m1-9 as superseded. Update any doc the Task 4 grep found.
- [x] **Step 5: Full verification:** `stylua --check src scripts`, `selene src`, `lune run tests/run`, `rojo build -o build/m1.rbxl`. Read the output of each.
- [x] **Step 6:** Hand over, including `build/m1.rbxl` if the owner wants it, and the list of old files for the owner to delete (`src/client/Maps/CanyonMap.luau`, `src/client/Maps/MapLoader.client.luau`, `src/client/Maps/TestArea.luau`, and the older `src/server/Maps/CanyonTerrain.luau`, `src/server/TestArea.luau`). Suggested commit: `docs(decisions): baked rock canyon (M1.10)`.
