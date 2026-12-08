# Tighter Turning and Airbrake Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Space becomes an airbrake (drag plus raised fly-by-wire caps), the limiter override is removed, and the F-16 is game-tuned to turn much tighter and respond faster.

**Architecture:** `StickInputs.limiterOverride` becomes `airbrake`. The F-16 config gains a second limits table, `airbrakeFbw`, and `FlyByWire.activeLimits` picks one, used by the FBW and the instructor. Airbrake drag is a new pure function in `Aerodynamics`, added to the force sum in `Simulator.step`. Handling is tuned through config (`liftScale`, pitch power, limits, actuator rate) and the instructor gains, measured headless against the spec's targets.

**Tech Stack:** Luau (`--!strict`), Lune test runner (`lune run tests/run.luau`), StyLua, Selene, Rojo.

**Spec:** `docs/superpowers/specs/2026-12-09-tight-turning-airbrake-design.md`

## Global Constraints

- Follow `CLAUDE.md`: no comments, `--!strict` first line, named constants with units, FlightModel stays pure.
- Damage numbers are unchanged: onset +15 / −5 G, 0.10 per G per second, proximity rules as now.
- Normal caps are about +12 / −4 G, 30° AoA, roll about 5.5 rad/s, actuator about 120°/s. Normal flight must stay below 15 G.
- Airbrake caps are about +20 G and 35° AoA, with the negative cap and roll rate the same as normal.
- `liftScale` is about 1.4.
- The airbrake doesn't change the throttle.
- `flightModelVersion` = 2.
- Verification before done: `stylua --check src tests`, `selene src` (0 warnings), `lune run tests/run.luau` all pass, and `rojo build -o build/m1.rbxl` succeeds.

## Review Focus

1. **Releasing the brake above the normal cap** (for example at 18 G): G comes back under about 12.5 G within 1.5 s, with no pitch bobble. The test goes in Task 1.
2. **Holding the brake at low speed** (100 m/s, full pull): AoA never passes about 36°, the jet doesn't depart, and the state stays finite. The test goes in Task 3.
3. **Brake and boost together:** both forces apply, and the result is deterministic. The test goes in Task 2.
4. **A non-boolean airbrake from a cheating or buggy client** counts as off. The test goes in Task 1 (it replaces the old override test).
5. **Keyboard pitch keys while braking:** full key pitch maps to the airbrake cap, because the FBW applies `activeLimits` to the stick. The FBW test in Task 1 covers this. KeyboardStick itself doesn't change.

---

### Task 1: Airbrake input and active FBW limits (override removed)

**Files:**
- Modify: `src/shared/Types.luau`: `StickInputs.limiterOverride` → `airbrake: boolean`; `AircraftConfig` gains `airbrakeFbw: FlyByWireLimits`.
- Modify: `src/shared/Aircraft/F16.luau`: add `airbrakeFbw = { maxPositiveG = 20, maxNegativeG = -3.0, maxAoaRad = math.rad(35), maxRollRateRadPerSec = 4 }`. Task 3 retunes the normal set and keeps negative G and roll rate equal across both sets.
- Modify: `src/shared/FlightModel/FlyByWire.luau`: delete the `limiterOverride` direct-deflection branch; use active limits in the pitch and roll targets.
- Modify: `src/shared/FlightModel/Simulator.luau`: sanitise `airbrake = inputs.airbrake == true`.
- Modify: `src/shared/Control/MouseAimInstructor.luau`: the parameter `limiterOverride: boolean` becomes `airbrake: boolean`, and stick mapping uses `FlyByWire.activeLimits(config, airbrake)`.
- Test: `tests/shared/FlyByWire.spec.luau`, `tests/shared/Simulator.spec.luau`, `tests/shared/Envelope.spec.luau`, `tests/shared/MouseAimInstructor.spec.luau`, `tests/shared/F16.spec.luau`

**Interfaces:**
- Produces: `FlyByWire.activeLimits(config: Types.AircraftConfig, airbrake: boolean): Types.FlyByWireLimits`.
- Produces: `MouseAimInstructor.compute(state, aimDirectionWorld, throttle, airbrake: boolean, config): Types.StickInputs`, with `airbrake` passed through.
- Produces: `StickInputs.airbrake: boolean`.

- [ ] **Step 1: Rewrite the override tests as airbrake tests.** Replace `limiterOverride` with `airbrake` in every test helper. Then:
  - FlyByWire: delete "override keeps pulling…", "override ignores the AoA limit…" and "override maps pitch stick directly to deflection". Rename "roll and yaw commands are the same with or without override" to "…with or without airbrake".
  - FlyByWire, new tests:
    - "activeLimits picks the airbrake set only while braking": `expectEqual(FlyByWire.activeLimits(F16, true), F16.airbrakeFbw)` and `expectEqual(FlyByWire.activeLimits(F16, false), F16.fbw)`.
    - "airbrake keeps pulling a full pull at 14 g": pitch command at 14 G is greater than the current surface with `airbrake = true`, and less than it with `false` (the normal cap is still 9 at this point, and 12 after Task 3).
    - "airbrake AoA limiter reduces a full pull at 37 deg": pitch command at 37° with `airbrake = true` is less than the current surface.
  - Simulator: "a non-boolean limiter override counts as off" becomes "a non-boolean airbrake counts as off" (same body, field `airbrake`). The two override-pull damage tests use an airbrake full pull instead, `{ pitch = 1, …, airbrake = true }`, renamed "an airbrake full pull…".
  - Envelope: replace `override_exceeds_limits` with `airbrake_exceeds_damage_onset`: a 300 m/s sea-level full pull with the airbrake reaches a peak above `F16.airframe.positiveDamageOnsetG` and no higher than `F16.airbrakeFbw.maxPositiveG + 0.5`.
  - Envelope: delete `override_can_stall`. Stalling on demand is gone by owner decision, and Task 3's low-speed brake test replaces it.
  - Envelope, new test `airbrake_release_returns_to_normal_cap`: at 300 m/s, full pull with the brake for 2 s, then full pull without it. Over the last 0.5 s of a further 2 s, peak G ≤ `F16.fbw.maxPositiveG + 0.5`.
  - MouseAimInstructor: "throttle and limiter override pass through unchanged" becomes "throttle and airbrake pass through unchanged". New test, "airbrake rescales the instructor's pull to the airbrake cap": for a 2° aim, braking pitch ≈ base pitch × `(fbw.maxPositiveG − 1)/(airbrakeFbw.maxPositiveG − 1)` within `MAPPING_TOLERANCE`.
  - F16: "airbrake limits raise G and AoA above normal and past the damage onset": `airbrakeFbw.maxPositiveG > airframe.positiveDamageOnsetG`, `airbrakeFbw.maxAoaRad > fbw.maxAoaRad`, and equal negative G and roll rate.
- [ ] **Step 2: Run `lune run tests/run.luau`.** Expected: FAIL on `activeLimits` being nil and on the airbrake cases.
- [ ] **Step 3: Implement the interfaces above.** `targetLoadFactorG`, `aoaLimitedErrorG` and the roll rate read from `activeLimits(config, inputs.airbrake)`. `FlyByWire.stickForLoadFactorG` is unchanged; the instructor passes it the active limits. Also rename the remaining `limiterOverride = false` literals in tests to `airbrake = false`.
- [ ] **Step 4: Run `lune run tests/run.luau`.** Expected: all pass.
- [ ] **Step 5: Commit** with `feat(flight): airbrake input selects raised FBW limits; remove limiter override`.

### Task 2: Airbrake drag

**Files:**
- Modify: `src/shared/Types.luau`: `AircraftConfig.airbrakeDragCoefficient: number`.
- Modify: `src/shared/Aircraft/F16.luau`: `airbrakeDragCoefficient = 0.15`, a starting value that Task 3 tunes.
- Modify: `src/shared/FlightModel/Aerodynamics.luau`: add the function below.
- Modify: `src/shared/FlightModel/Simulator.luau`: when `appliedInputs.airbrake`, add `Aerodynamics.airbrakeForceBody(aero, config)` to `aero.forceBody` before thrust.
- Test: `tests/shared/Aerodynamics.spec.luau`, `tests/shared/Simulator.spec.luau`

**Interfaces:**
- Produces: `Aerodynamics.airbrakeForceBody(aero: AeroResult, config: Types.AircraftConfig): Vec3.Vec3`. This is a force opposing the body-frame airflow, with magnitude `config.airbrakeDragCoefficient * aero.dynamicPressure * config.wingAreaM2`. The direction comes from `aero.aoaRad` and `aero.betaRad`: airflow direction = `(sin β, −sin α cos β, −cos α cos β)`, and the force is along its negative. It returns `Vec3.zero` when `aero.airspeed` is below 1 m/s.

- [ ] **Step 1: Write the failing tests.**
  - Aerodynamics: "airbrake force opposes the airflow with magnitude Cd·q·S". At α 10° and β 5°, the dot product of the force with the airflow direction is ≈ −Cd·q·S (1e-9), and its cross product with that direction ≈ 0.
  - Aerodynamics: "airbrake force is zero at zero airspeed".
  - Simulator: "airbrake slows the jet more than the same flight without it": from cruise at 250 m/s, neutral stick, throttle 0.8, for 3 s, braked final speed < unbraked final speed − 10 m/s.
  - Simulator: "airbrake with boost is deterministic and both apply". Fly `{ airbrake = true, boost = true }` twice and `expectSameState`. Its speed is above airbrake-only and below boost-only.
- [ ] **Step 2: Run the tests.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests.** Expected: all pass.
- [ ] **Step 5: Commit** with `feat(flight): airbrake drag force`.

### Task 3: Game-tuned handling (tuning task)

**Files:**
- Modify: `src/shared/Types.luau`: `AircraftConfig.liftScale: number`.
- Modify: `src/shared/FlightModel/Aerodynamics.luau`: multiply the sampled lift coefficient by `config.liftScale` in `forceBodyFor`, so induced drag uses the scaled lift.
- Modify: `src/shared/Aircraft/F16.luau`:
  - `liftScale` about 1.4;
  - `controlPower.pitch` raised until a full pull at 120 m/s reaches the AoA cap;
  - `fbw` about `{ +12, −4, 30°, 5.5 }`, with `airbrakeFbw` negative G and roll rate matched to it;
  - `actuatorRateRadPerSec` about `math.rad(120)`;
  - `airbrakeDragCoefficient` tuned;
  - `flightModelVersion = 2`.
- Modify: `src/shared/Control/MouseAimInstructor.luau`: retune `PITCH_ANGLE_GAIN_PER_SEC`, `PITCH_RATE_DAMPING_GAIN`, `ROLL_ANGLE_GAIN_PER_SEC`, `ROLL_RATE_DAMPING_GAIN` and `AIM_ROLL_FULL_AUTHORITY_ANGLE_RAD` as needed.
- Test: `tests/shared/F16.spec.luau`, `tests/shared/Envelope.spec.luau`, `tests/shared/Aerodynamics.spec.luau`, plus a new `tests/shared/Handling.spec.luau`.

**Interfaces:**
- Consumes: Tasks 1 and 2.

- [ ] **Step 1: Write the failing tests.**
  - F16, "fly-by-wire limits match the constraints": update to the final values. Add "lift scale is game-tuned between 1.3 and 1.5". "identity and versioning fields" expects version 2.
  - Envelope `fbw_caps_g`: change the bounds to `F16.fbw.maxPositiveG + 0.5` and `F16.fbw.maxAoaRad + math.rad(1)`, and also assert the peak is below `F16.airframe.positiveDamageOnsetG`.
  - Aerodynamics: any test that pins the raw table lift now expects `× F16.liftScale`. Update those values; don't loosen tolerances.
  - Handling.spec. Reuse the instructor closed-loop helpers pattern from `MouseAimInstructor.spec.luau`; 1,000 m, instructor flying.
    - "nose reaches an aim 60 deg right within 2.5 s at 250 m/s": within 2°.
    - "a held 180 deg turn takes under 8.0 s at 150 m/s and under 7.5 s at 250 m/s": full throttle, aim kept 90° right of the nose in the horizontal plane. The baselines were 9.2 and 9.4 s.
    - "small nudges overshoot at most 2 deg": 10° up and 10° right at 250 m/s.
    - "airbrake in a hard turn takes 250 m/s to between 130 and 170 m/s within 4 s": full throttle, brake held, same turning aim. Airspeed at 4 s is in that range, and the minimum over 8 s stays above 90 m/s.
    - "braked low-speed full pull stays controlled": 100 m/s, brake held, full pull for 5 s. Peak AoA ≤ `airbrakeFbw.maxAoaRad + math.rad(1)`, and the state stays finite.
- [ ] **Step 2: Run the tests.** Expected: FAIL.
- [ ] **Step 3: Tune.** Change the config values and instructor gains above, iterating with a headless measurement script kept outside `src` and `tests`, until Handling.spec and every existing instructor test pass. Don't edit any existing instructor test's bounds. If a target can't be met without breaking one, stop and report the numbers.
- [ ] **Step 4: Run the full suite, `stylua --check src tests` and `selene src`.** Expected: all pass.
- [ ] **Step 5: Commit** with `feat(flight): game-tuned lift, limits and instructor for tighter turning`, including the final measured numbers in the body.

### Task 4: Client wiring, HUD label and docs

**Files:**
- Modify: `src/client/Input/InputReader.luau`: `LIMITER_OVERRIDE_KEY` → `AIRBRAKE_KEY = Enum.KeyCode.Space`, the field `airbrakeHeld`, and the method `InputReader.airbrakeHeld(self): boolean` (replaces `overrideHeld`).
- Modify: `src/client/Jet/JetController.client.luau`: pass `input:airbrakeHeld()` to the instructor; `StickInputs.airbrake`; the HUD controls field `airbrake`.
- Modify: `src/client/UI/Hud.luau`: the controls type gets `airbrake: boolean` (replaces `limiterOverride`); `newOverrideLabel` → `newAirbrakeLabel`, label text `"AIRBRAKE"`, same position and colour.
- Modify: `docs/playtest/m1-checklist.md`: replace the Space-override items with the airbrake checks listed in the decision doc.
- Create: `docs/decisions/m1-7-tight-turning-airbrake.md` with the final numbers, before and after measurements, test changes and the playtest list.
- Modify: the `2026-12-07-jet-racing-design.md` §8.2 "Limiter override" bullet: it now points to the new spec.

- [ ] **Step 1: Make the edits.** This is client glue, so it's covered by the playtest rather than unit tests, per CLAUDE.md.
- [ ] **Step 2: Verify.** `grep -rn "limiterOverride\|overrideHeld\|OVERRIDE" src tests` returns nothing. `stylua --check src tests`, `selene src`, `lune run tests/run.luau` and `rojo build -o build/m1.rbxl` all pass.
- [ ] **Step 3: Commit** with `feat(client): Space is the airbrake; HUD shows AIRBRAKE`.
