# Pedal Throttle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Shift and Space work as an accelerator and a brake pedal (full afterburner / cruise / idle plus airbrake). The scroll-wheel throttle and boost are removed.

**Architecture:** A new pure shared module `PedalThrottle` maps the two held keys to a throttle setting. `InputReader` drops the scroll wheel and boost and uses that mapping. Boost is removed from `StickInputs`, `Engine`, `Simulator`, `AirframeDamage`, `HudFormat`, the F-16 config and the HUD, together with its tests. A final measurement task runs idle-plus-airbrake braking headless and stops for the owner.

**Tech Stack:** Luau (`--!strict`), Lune test runner (`lune run tests/run.luau`), StyLua, Selene, Rojo.

**Spec:** `docs/superpowers/specs/2026-12-11-pedal-throttle-design.md`

## Global Constraints

- Follow `CLAUDE.md`: no comments, `--!strict` first line, named constants with units, FlightModel stays pure.
- Throttle settings: neither key = **0.9** (cruise, `Engine.AFTERBURNER_THRESHOLD`), Shift = **1.0**, Space = **0.0**, Shift + Space = **1.0**. The airbrake is on whenever Space is held.
- The throttle setting jumps. Smoothing comes only from the existing engine spool lag. No speed hold and no clamping.
- `airbrakeDragCoefficient` (0.4) is **not** changed in this plan. Task 3 measures and reports. The owner decides.
- Removing boost tests is allowed (owner decision, 2026-12-11). No other test is weakened or removed.
- *Builder's call:* `flightModelVersion` goes from 2 to 3, because removing boost changes which inputs the sim accepts.
- Verification before done: `stylua --check src tests`, `selene src` (0 warnings), `lune run tests/run.luau` all pass, and `rojo build -o build/m1.rbxl` succeeds.

## Review Focus

1. **Both keys held:** the throttle is 1.0 and the airbrake is on. Test in Task 1.
2. **A stale `boost = true` field from an old or cheating client** has no effect: same thrust, no damage. Test in Task 2.
3. **Typing in a text box while holding Shift or Space** doesn't move the throttle. `isKeyHeld` already returns false while typing; Task 1 routes both keys through it. Playtest check.
4. **Respawn while holding Shift:** the setting follows the keys from the first frame. There is no stored throttle left to reset. Covered by the design of Task 1; playtest check.
5. **Idle plus airbrake in a long turn approaches stall:** measured in Task 3, not fixed silently.

---

### Task 1: Pedal throttle mapping and input reader

**Files:**
- Create: `src/shared/Control/PedalThrottle.luau`
- Create: `tests/shared/PedalThrottle.spec.luau`
- Modify: `src/client/Input/InputReader.luau`

**Interfaces:**
- Produces: `PedalThrottle.setting(accelerateHeld: boolean, brakeHeld: boolean): number`, and the exported constants `PedalThrottle.CRUISE_THROTTLE` (= `Engine.AFTERBURNER_THRESHOLD`), `PedalThrottle.FULL_THROTTLE` (1), `PedalThrottle.IDLE_THROTTLE` (0).
- `InputReader:throttle()` and `InputReader:airbrakeHeld()` keep their signatures. `InputReader:boosting()` stays until Task 2 removes it.

- [ ] **Step 1: Write the failing tests** in `tests/shared/PedalThrottle.spec.luau`, in the style of the other specs (TestKit):
  - "no pedal held cruises at full military power": `setting(false, false)` equals `0.9` and equals `Engine.AFTERBURNER_THRESHOLD`.
  - "accelerator held gives full afterburner": `setting(true, false) == 1`.
  - "brake held cuts to idle": `setting(false, true) == 0`.
  - "both held: the accelerator wins the throttle": `setting(true, true) == 1`.
- [ ] **Step 2: Run `lune run tests/run.luau`.** Expected: FAIL, because the `PedalThrottle` module doesn't exist.
- [ ] **Step 3: Implement `PedalThrottle.setting`.** The accelerator check comes first, then the brake, then cruise.
- [ ] **Step 4: Run `lune run tests/run.luau`.** Expected: all pass.
- [ ] **Step 5: Rewire `InputReader`.**
  - Remove `THROTTLE_PER_SCROLL_NOTCH`, `INITIAL_THROTTLE`, `throttleSetting`, `pendingScrollNotches` and the `InputChanged` mouse-wheel connection.
  - Rename `BOOST_KEY` to `ACCELERATE_KEY` (`Enum.KeyCode.LeftShift`) and the field `boostKeyHeld` to `accelerateKeyHeld`.
  - `throttle()` returns `PedalThrottle.setting(self.accelerateKeyHeld, self.airbrakeKeyHeld)`.
  - `boosting()` returns `false` for now. Task 2 deletes it and its callers in the same change.
  - `reset` no longer touches the throttle.
- [ ] **Step 6: Run `stylua --check src tests`, `selene src` and `lune run tests/run.luau`.** Expected: all pass, 0 warnings.
- [ ] **Step 7: Commit:** `feat(input): Shift and Space work as throttle pedals`.

### Task 2: Remove boost

**Files:**
- Modify: `src/shared/Types.luau`: drop `StickInputs.boost`, `AirframeLimits.boostDamagePerSecond` and `AircraftConfig.boostThrustMultiplier`.
- Modify: `src/shared/Aircraft/F16.luau`: drop `boostThrustMultiplier` and `boostDamagePerSecond`, and set `flightModelVersion = 3`.
- Modify: `src/shared/FlightModel/Engine.luau`: delete `Engine.boostThrust`.
- Modify: `src/shared/FlightModel/Simulator.luau:103-130,160-166`: drop boost sanitising, boost thrust and the boost argument to the airframe step.
- Modify: `src/shared/FlightModel/AirframeDamage.luau:25-50`: drop the `boosting` parameter from `netDamageRatePerSecond` and `step`.
- Modify: `src/shared/HudFormat.luau:90-100`: drop the `boosting` parameter. `isStressed` becomes `isBeyondDamageOnset(loadFactorG, limits)` only.
- Modify: `src/client/UI/Hud.luau`: drop the BOOST label and its position constant, and the `boost` field from `HudControls`.
- Modify: `src/client/Jet/JetController.client.luau:262,377`: drop `boost = input:boosting()`.
- Modify: `src/client/Input/InputReader.luau`: delete `boosting()`.
- Tests: delete the boost tests in `tests/shared/Engine.spec.luau:86-95`, `tests/shared/AirframeDamage.spec.luau` (`holdBoosting` and the boost tests at 182-232) and `tests/shared/Simulator.spec.luau:341-432` (boost tests only). In `Simulator.spec` "airbrake with boost is deterministic and both apply" (about line 452), drop the boost half. The test becomes "airbrake is deterministic" and keeps its airbrake assertions. Update `F16.spec.luau:124` to expect version 3.

**Interfaces:**
- Consumes: Task 1's `InputReader`.
- Produces: `AirframeDamage.netDamageRatePerSecond(loadFactorG, proximityFactor, limits)` and `AirframeDamage.step(airframe, loadFactorG, proximityMeters, limits, dt)` with the boolean removed. `HudFormat`'s airframe status function loses its last parameter.

- [ ] **Step 1: Write the failing test** in `tests/shared/Simulator.spec.luau`: "a stale boost field changes nothing". Fly `cruiseState()` for 3 s with inputs `{ ..., throttle = CRUISE_THROTTLE, airbrake = false }` plus `boost = true :: any`, and fly the same without the field, with nothing nearby (`math.huge`). Assert equal velocity and position (`expectEqual` on components) and `airframe.damage == 0` for both.
- [ ] **Step 2: Run `lune run tests/run.luau`.** Expected: FAIL, because boost still adds thrust and damage.
- [ ] **Step 3: Remove boost everywhere listed under Files, and delete the listed boost tests.**
- [ ] **Step 4: Verify.** `grep -rni "boost" src tests` matches only `SpeedFeel`'s `ColorBoost` / `colorBoost` names. `stylua --check src tests`, `selene src`, `lune run tests/run.luau` and `rojo build -o build/m1.rbxl` all pass.
- [ ] **Step 5: Commit:** `feat(flight): remove boost; flight model version 3`.

### Task 3: Measure idle-plus-airbrake braking and stop for the owner

**Files:**
- Create (scratch, not committed): a Lune script in the session scratchpad that requires the shared modules the way `tests/shared/Handling.spec.luau` does.

- [ ] **Step 1: Measure, using the `Handling.spec` setup** (`startAt(250)` at its altitude, `MouseAimInstructor.compute` plus `Simulator.step`, nothing nearby):
  - a. straight braking at idle for 4 s: the speed at the end;
  - b. a hard level turn (`levelRightOfNose`) braking at idle for 8 s: seconds to 150 m/s, the minimum airspeed and the peak AoA;
  - c. the same turn without the airbrake at cruise 0.9 for comparison: the minimum airspeed;
  - d. the full-throttle brake-turn from the existing test, as a baseline.
- [ ] **Step 2: Report the numbers to the owner** next to the spec's targets: 250 to 150 m/s in about 3 to 4 s, and staying well above 75 m/s. **Stop.** Don't change `airbrakeDragCoefficient`. If the owner picks a new value, that's a follow-up task that updates the spec, the config and the `Handling.spec` thresholds the owner agrees to, and adds an idle brake-turn test pinning the agreed numbers.

## Playtest checklist (after Task 2)

1. Spawn with no keys held: the jet settles at cruise, and the throttle bar sits just under the afterburner mark.
2. Hold Shift: the afterburner lights, the FOV kicks wider and speed builds. Let go: thrust eases back over about 1.5 s, with no jolt.
3. Hold Space at speed: the jet slows hard, AIRBRAKE shows and the bar drops to empty. Let go: it recovers toward cruise.
4. Do a long brake-turn with Space held: does it bleed toward stall too quickly?
5. Hold Shift and Space together in a turn: you get a tight, powered turn.
6. Scrolling does nothing. Shift no longer damages the airframe. No BOOST label appears.
