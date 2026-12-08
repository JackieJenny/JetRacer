# Airframe Damage and Ground-Proximity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the pilot G model and the G screen effects with airframe damage. Damage builds from over-G, is healed and prevented by flying close to terrain, and explodes the jet at 100%. Add the HUD health bar, the REPAIRING and PROTECTED tags, and the LOW ALTITUDE / TERRAIN warning.

**Architecture:** A pure `AirframeDamage` module in `src/shared/FlightModel` is advanced inside `Simulator.step`. It takes the load factor and a per-step proximity distance, which the caller supplies and the simulator sanitises. The client measures proximity with body-relative rays at 30 Hz, built from a pure direction helper in shared. The HUD gets pure formatting helpers in `HudFormat`.

**Tech Stack:** Luau (`--!strict`), Rojo 7, Lune tests, StyLua, Selene, luau-analyze.

**Spec:** `docs/superpowers/specs/2026-12-08-airframe-damage-design.md` (and the M1 spec `2026-12-07-jet-racing-design.md` for everything not replaced).

## Global Constraints

- All `CLAUDE.md` rules apply. **No comments in code.** `src/shared` stays pure. Never weaken an existing test bound except tests that cover removed code (PilotG and the unconscious path), which are deleted along with that code.
- Damage is stored as a fraction from 0 to 1. Displayed values are percentages.
- Damage onset is **+10 G**, and negative damage onset is **−5 G**. The rate is **0.10 per second for each G beyond onset**.
- Proximity factor P: **1 at ≤ 10 m**, falling linearly to **0 at ≥ 50 m**. "Nothing nearby" is `math.huge` and gives P = 0.
- Healing is **0.15 per second × P**. Damage taken is the raw damage rate **× (1 − P)**. Healing continues while over-G.
- Destroyed means damage ≥ 1. Once set, destroyed stays true until respawn.
- Proximity rays: **10 directions** (down, forward, back, left, right, up, and four 45° down-diagonals: forward, back, left, right), each **50 m** long. They are sampled at **30 Hz** on the client, excluding the jet. Distance is measured from the jet origin.
- Warning thresholds: show when the nearest surface is ≤ 50 m, critical (red) at ≤ 10 m. The text is "LOW ALTITUDE" when the nearest hit came from the straight-down ray, otherwise "TERRAIN". Flash rate goes linearly from **2 Hz at 50 m to 8 Hz at 10 m**, and stays solid when critical.
- Health bar colours: green above 50% health, orange from 50% down to 25%, red below 25%.
- Removals: `PilotG.luau`, `GEffects.luau`, `Types.PilotState`, `FlightState.pilot`, and the simulator's unconscious-pilot input override.

## Review Focus

1. **Proximity is NaN, negative or huge** (a bad ray result or a cheating client). `Simulator.step` sanitises it: non-finite becomes `math.huge`, negative becomes 0. Damage stays finite. Owner: Task 2.
2. **A very large dt or a long sustained 25 G pull.** Damage clamps at 1, never overshoots or goes negative, and destroyed latches. Owner: Task 1.
3. **Healing at 0% damage.** It never goes below 0. Owner: Task 1.
4. **A ray hits the jet's own parts.** It must be excluded, or the jet would always be "near terrain". Owner: Task 3 (the exclude list is pinned in the code step; verified in playtest).
5. **Respawn after an explosion.** The new state is undamaged and not destroyed, and the HUD resets. Owner: Task 3 (it uses `Simulator.initialState`, whose test asserts damage = 0 and destroyed = false in Task 2).

---

### Task 1: AirframeDamage pure module

**Files:** Create `src/shared/FlightModel/AirframeDamage.luau` and `tests/shared/AirframeDamage.spec.luau`. Modify `src/shared/Types.luau` (add `AirframeState`) and `src/shared/Aircraft/F16.luau` plus the `AircraftConfig` type (add an `airframe` block).

**Interfaces — Produces:**
- `Types.AirframeState = { damage: number, destroyed: boolean }`
- `AircraftConfig.airframe = { positiveDamageOnsetG: number, negativeDamageOnsetG: number, damagePerGPerSecond: number, fullProximityMeters: number, proximityRangeMeters: number, healPerSecond: number }`. The F-16 values are 10, −5, 0.10, 10, 50 and 0.15.
- `AirframeDamage.initial(): AirframeState`
- `AirframeDamage.proximityFactor(distanceMeters: number, limits): number`, returning 0..1
- `AirframeDamage.advance(airframe: AirframeState, loadFactorG: number, proximityMeters: number, limits, dt: number): AirframeState`

- [ ] **Step 1: Failing tests** (`dt` is 1/240; "for N s" means N·240 steps):
  - `initial` is damage 0, not destroyed.
  - `proximityFactor`: at 5 → 1, 10 → 1, 30 → 0.5, 50 → 0, 80 → 0, `math.huge` → 0.
  - 12 G, far (`math.huge`), for 1 s → damage ≈ 0.20 ±1e-6.
  - 9.9 G, far, for 10 s → damage 0.
  - −6 G, far, for 1 s → ≈ 0.10.
  - 12 G at 10 m for 5 s → damage stays 0. The full-protection case.
  - 12 G at 30 m for 1 s, starting from 0 → ≈ 0.025, because half protection (0.10/s taken) minus half healing (0.075/s) leaves +0.025/s. Starting from 0.5 → ≈ 0.525.
  - Damage 0.6 at 1 G and 10 m for 2 s → ≈ 0.30.
  - Damage 0 at 1 G and 5 m → stays 0. This is Review Focus 3.
  - 25 G, far, one step with dt = 10 → damage exactly 1 and destroyed. Then 1 G at 5 m for 10 s → still destroyed. This is Review Focus 2.
  - `advance` does not mutate its input.
- [ ] **Step 2:** Run `lune run tests/run`. Expected: FAIL (module missing).
- [ ] **Step 3:** Implement. The rate is `damageRate·(1−P) − healPerSecond·P`, integrated over dt and clamped to [0, 1]. destroyed = previous destroyed or damage ≥ 1.
- [ ] **Step 4:** Full verification (tests, stylua, selene, luau-analyze on `src/shared` and `tests`). Expected: all clean.
- [ ] **Step 5:** Commit `feat(flight): airframe damage with ground-proximity healing and protection`.

### Task 2: Simulator integration, and removal of the pilot G model

**Files:** Modify `src/shared/FlightModel/Simulator.luau` and `src/shared/Types.luau`. Delete `src/shared/FlightModel/PilotG.luau` and `tests/shared/PilotG.spec.luau`. Modify `tests/shared/Simulator.spec.luau`, plus any spec that calls `step` or `advance`.

**Interfaces:**
- **Consumes:** Task 1.
- **Produces:**
  - `FlightState.airframe: AirframeState`, which replaces `pilot`.
  - `Simulator.step(state, inputs: StickInputs, config, proximityMeters: number): StepResult`.
  - `Simulator.advance(stepper, state, frameSeconds, inputs, config, proximityMeters: number, onStep)`.
  - `Telemetry` gains `proximityFactor: number`.

- [ ] **Step 1: Failing tests:**
  - `initialState(...)` has airframe damage 0, not destroyed. This is Review Focus 5.
  - An override full pull from 300 m/s with proximity `math.huge` for 3 s ends with damage > 0.
  - The same pull with proximity 5 ends with damage 0. Both runs produce identical position and velocity, so damage has no effect on flight.
  - Proximity NaN, −20 and +inf each give the same step result as `math.huge`, −20 as 0, and +inf as `math.huge` respectively. Assert equality against the sanitised value. This is Review Focus 1.
  - The old `unconscious_pilot_neutralizes_stick` test is deleted: full stick at 15 G is now always obeyed.
  - Telemetry `proximityFactor` is 1 at 5 m.
- [ ] **Step 2:** Run tests. Expected: FAIL.
- [ ] **Step 3:** Implement:
  - Remove PilotG, PilotState, `pilot` and the unconscious override.
  - Sanitise proximity inside `step`: non-finite becomes `math.huge`, and negatives clamp to 0.
  - Advance the airframe with the step's load factor.
  - Update every `step` and `advance` caller in `tests/`, passing `math.huge` where proximity is irrelevant. No envelope bound changes.
- [ ] **Step 4:** Full verification, plus `rojo build`. The client still references PilotG, so the build may fail. Allow that until Task 3 and note it in the report.
- [ ] **Step 5:** Commit `feat(flight): integrate airframe damage into the simulator and remove the pilot G model`.

### Task 3: Client proximity sensor, explosion, and removal of the G effects

**Files:**
- Create `src/shared/Control/ProximityRays.luau`, `tests/shared/ProximityRays.spec.luau` and `src/client/Jet/ProximitySensor.luau`.
- Modify `src/client/Jet/JetController.client.luau`.
- Delete `src/client/UI/GEffects.luau`.

**Interfaces:**
- **Consumes:** Task 2's `step` and `advance` signatures.
- **Produces:**
  - `ProximityRays.directions(orientation: Quat): { { direction: Vec3, isStraightDown: boolean } }`. It returns 10 world-space unit vectors, built from the body frame and the Global Constraints list. "Straight down" is world −Y, not body-down, so a banked jet still gets a true altitude ray.
  - `ProximitySensor.new(excludeInstances: {Instance})`, with `:sample(positionMeters: Vec3, orientation: Quat): ProximityReading`, where `ProximityReading = { distanceMeters: number, isStraightDown: boolean }`. The distance is `math.huge` when nothing hits within 50 m.

- [ ] **Step 1: Failing tests (ProximityRays):**
  - It returns exactly 10 directions, all of unit length.
  - Exactly one has `isStraightDown`, and it equals (0, −1, 0) for any orientation, including a 90° bank and inverted.
  - At the identity orientation, the set contains body forward (0, 0, −1), up (0, 1, 0), and the forward-down diagonal normalise((0, −1, −1)).
- [ ] **Step 2:** Run tests. Expected: FAIL. Implement. Expected: PASS.
- [ ] **Step 3:** Implement `ProximitySensor`. Use `workspace:Raycast(origin, direction·50 studs via Units, params)`, where params use `Exclude` with the jet model's parts. Keep the nearest hit distance, and whether it came from the straight-down ray. This is Review Focus 4.
- [ ] **Step 4:** Wire it into `JetController`:
  - Sample at 30 Hz, using frame time accumulated at the render step. Pass the latest `distanceMeters` into `Simulator.advance`.
  - In `onStep`, also treat `result.state.airframe.destroyed` as a crash: the same explode, 2 s freeze and respawn path as a collision, sharing that code, not a copy.
  - Respawn builds a fresh `initialState`.
  - Remove GEffects creation, updates and the require, and delete the file.
- [ ] **Step 5:** Full verification, plus `rojo build -o build/m1.rbxl`. Expected: all clean.
- [ ] **Step 6:** Commit `feat(client): proximity sensor, explode at full damage, remove G screen effects`.

### Task 4: HUD health bar, status tags and proximity warning

**Files:** Modify `src/shared/HudFormat.luau`, `tests/shared/HudFormat.spec.luau` and `src/client/UI/Hud.luau`. Modify `JetController` to pass the new inputs.

**Interfaces:**
- **Consumes:** `state.airframe`, `telemetry.loadFactorG`, `telemetry.proximityFactor` and `ProximityReading`.
- **Produces:**
  - `HudFormat.healthBand(damage: number): "green" | "orange" | "red"`
  - `HudFormat.formatHealth(damage: number): string`, for example "HEALTH 73%"
  - `HudFormat.proximityWarning(distanceMeters: number, isStraightDown: boolean): { text: string, flashHz: number, critical: boolean }?`
  - `HudFormat.airframeStatus(loadFactorG: number, proximityFactor: number, damage: number, limits): "PROTECTED" | "REPAIRING" | nil`. PROTECTED is shown when the load factor is beyond either onset and P > 0. Otherwise REPAIRING is shown when P > 0 and damage > 0.

- [ ] **Step 1: Failing tests:**
  - `healthBand`: 0.4 → green, 0.5 → orange, 0.75 → orange, 0.76 → red.
  - `formatHealth(0.273) == "HEALTH 73%"`.
  - `proximityWarning(60, true)` → nil.
  - `proximityWarning(50, true)` → `{ text = "LOW ALTITUDE", flashHz = 2, critical = false }`.
  - `proximityWarning(30, false)` → text "TERRAIN", flashHz 5.
  - `proximityWarning(10, true)` → critical true.
  - `proximityWarning(math.huge, true)` → nil.
  - The `airframeStatus` tests pass `F16.airframe` as `limits`.
  - `airframeStatus(12, 1, 0.3)` → "PROTECTED".
  - `airframeStatus(5, 0.5, 0.3)` → "REPAIRING".
  - `airframeStatus(5, 0.5, 0)` → nil.
  - `airframeStatus(12, 0, 0.3)` → nil.
- [ ] **Step 2:** Run tests. Expected: FAIL. Implement. Expected: PASS.
- [ ] **Step 3:** Hud:
  - Add a health bar with label, coloured by band.
  - Add a status tag.
  - Add a centred warning label that flashes at `flashHz`. Visibility toggles on `os.clock()`-free accumulated time passed in from the controller. It is solid and red when critical, and amber otherwise.
- [ ] **Step 4:** Full verification, plus `rojo build`.
- [ ] **Step 5:** Commit `feat(hud): airframe health, repair/protect status and proximity warning`.

### Task 5: Docs

**Files:** Modify `docs/playtest/m1-checklist.md` and `docs/decisions/m1-rulings.md`. Add a "superseded by" note to §8.2 of the M1 spec.

- [ ] **Step 1:** Checklist:
  - Replace the G-LOC and greyout items with these checks: damage starts above 10 G with Shift; no damage at 10 m or closer from terrain; healing near walls and buildings; the explosion at 100%; respawn health reset; the warning text and flash behaviour.
  - Remove the stale G-effect judge items.
  - Add a judge item: "do the 50 m and 10 m distances and the rates feel right?"
- [ ] **Step 2:** Add the owner decisions from the airframe spec to the rulings doc, as an "M1.1 owner changes" section.
- [ ] **Step 3:** Commit `docs: airframe damage playtest checks and decisions`.
