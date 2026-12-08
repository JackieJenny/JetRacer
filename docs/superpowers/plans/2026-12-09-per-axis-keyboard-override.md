# Per-Axis Keyboard Override Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A held flight key takes over only its own axis, and the mouse-aim instructor keeps flying the others, as in War Thunder. Press and release blend smoothly with no stick jumps.

**Architecture:** `KeyboardStick` grows from "ramp three axes and say if any key is held" into a per-axis mixer. It keeps a key value, an authority (0–1) and the last output for each axis, and blends the key value with the instructor's stick. `JetController` computes the instructor's stick every frame and passes it through the mixer. Nothing else in the flight model changes.

**Tech Stack:** Luau, Rojo, Lune, StyLua, Selene, luau-analyze.

**Spec:** `docs/superpowers/specs/2026-12-08-keyboard-controls-design.md` (revision 2026-12-09)
**Replaces:** the "manual mode = all three axes" rule from `docs/superpowers/plans/2026-12-08-keyboard-controls.md` (already built).

## Global Constraints

- All `CLAUDE.md` rules apply, including "What to test": unit-test only the mixing logic. No tests for wiring or UI.
- Key map, ramp rates, scroll throttle, Left Shift boost, Space override and the TextBox-focus rule are unchanged.
- Per axis, each frame, in this order:
  1. `held` = either key on that axis is down.
  2. **Press edge** (`held` now, not held last frame): `keyValue = lastOutput`, `authority = 1`.
  3. If `held`: `authority = 1`, and `keyValue` moves toward the key target (−1, 0 or +1) at **4 per second**.
  4. If not `held`: `keyValue` moves toward 0 at **6 per second**, and `authority` moves toward 0 at **6 per second**.
  5. `output = instructor × (1 − authority) + keyValue × authority`, then store `lastOutput = output`.
- Both keys on one axis held count as `held`, with target 0.
- Every step uses the existing `moveToward`, so a large dt lands exactly on its target and never overshoots.
- Throttle, limiter override and boost pass through unchanged.

## Review Focus

1. **No jump on press.** The first frame after a press outputs the previous frame's output, moved by at most `4 × dt` toward the target. Owner: Task 1.
2. **No jump on release.** Output moves continuously from the key value to the instructor, and lands on the instructor exactly once authority reaches 0. One frame's step is at most `6 × dt × (|key − instructor| + 1)`. Owner: Task 1.
3. **Untouched axes are exactly the instructor.** With roll held, pitch and yaw outputs equal the instructor's values exactly. When authority is exactly 0, return the instructor value directly rather than through the blend formula, so no float residue leaks in. Owner: Task 1.
4. **Respawn and crash reset the mixer.** Owner: Task 2.

---

### Task 1: KeyboardStick per-axis mixer (pure)

**Files:** Modify `src/shared/Control/KeyboardStick.luau` and `tests/shared/KeyboardStick.spec.luau`.

**Interfaces — Produces:**
- `type KeyStates` — unchanged.
- `type AxisValues = { pitch: number, roll: number, yaw: number }`
- `type AxisMix = { keyValue: number, authority: number, held: boolean, lastOutput: number }`
- `type MixState = { pitch: AxisMix, roll: AxisMix, yaw: AxisMix }`
- `type HeldAxes = { pitch: boolean, roll: boolean, yaw: boolean }`
- `KeyboardStick.initial(): MixState` — everything 0 / false.
- `KeyboardStick.mix(state: MixState, keys: KeyStates, instructor: AxisValues, frameSeconds: number): (MixState, AxisValues)` — returns the new state and the blended pitch/roll/yaw.
- `KeyboardStick.heldAxes(keys: KeyStates): HeldAxes` — for the HUD.
- `advance`, `AxisState` and `isManual` are removed.

- [x] **Step 1: Failing tests** (replacing the old `advance`/`isManual` tests; the ramp-rate, both-keys and huge-dt cases kept in their new form):
  - **No keys:** from `initial()`, the output equals the instructor input exactly on all three axes.
  - **Press seeds from last output:** run one no-key frame with instructor roll 0.6 (lastOutput becomes 0.6), then hold D for 0.05 s → roll 0.8.
  - **Press opposite:** same setup, hold A for 0.1 s → roll 0.2.
  - **Other axes untouched:** with roll held, pitch and yaw outputs equal the instructor's pitch and yaw exactly.
  - **Release blend:** from keyValue 1, authority 1, held true, with instructor roll 0 and no keys: after 0.1 s, authority 0.4, keyValue 0.4, output 0.16. After 1 s, output equals the instructor's value exactly.
  - **Release has no jump:** each release frame's step stays within `6 × dt × (2 + 1)`.
  - **Re-press mid-blend:** the output on the press frame moves at most `4 × dt` from the previous frame's output.
  - **Both keys held:** A and D held, from keyValue 0.5, decays to 0 without crossing it, and authority stays 1.
  - **Huge dt:** one `mix` with dt = 10 lands every value exactly on its target.
  - **heldAxes:** reports only the axes with a key down.
- [x] **Step 2:** Run `lune run tests/run`. Expected: FAIL. Implement. Run full verification. Expected: PASS and clean.
- [ ] **Step 3:** Commit `feat(control): per-axis keyboard override blended with the mouse-aim instructor`.

### Task 2: Controller and HUD wiring, plus docs

**Files:** Modify `src/client/Jet/JetController.client.luau`, `src/client/UI/Hud.luau`, `docs/playtest/m1-checklist.md` and `docs/decisions/m1-rulings.md`.

**Interfaces:**
- **Consumes:** Task 1.
- **Produces:** `Hud:update`'s controls table changes `manual: boolean` to `manualAxes: { pitch: boolean, roll: boolean, yaw: boolean }`.

- [x] **Step 1: JetController `stickInputs(frameSeconds)`:**
  - always compute `instructor = MouseAimInstructor.compute(...)` as now;
  - `mixState, blended = KeyboardStick.mix(mixState, input:keyStates(), instructor, frameSeconds)`;
  - return `{ pitch = blended.pitch, roll = blended.roll, yaw = blended.yaw, throttle = instructor.throttle, limiterOverride = instructor.limiterOverride, boost = input:boosting() }`;
  - store `manualAxes = KeyboardStick.heldAxes(keys)` for the HUD;
  - on respawn and crash, reset `mixState = KeyboardStick.initial()` and clear `manualAxes`.
- [x] **Step 2: Hud:** the MANUAL tag reads `MANUAL` followed by the held axes (`PITCH`, `ROLL`, `YAW`, in that order). Hide it when none are held.
- [x] **Step 3: Docs:**
  - Rewrite checklist 1.10 "Keyboard flight and free look":
    - holding A/D rolls while the nose keeps tracking the mouse;
    - holding W/S pitches while roll keeps tracking;
    - pressing and releasing a key causes no visible jerk;
    - on release the jet turns back toward the camera direction;
    - the MANUAL tag lists the held axes;
    - typing in chat doesn't fly the jet.
  - Add an "M1.3 per-axis keyboard override" entry to the rulings doc. It should record the War Thunder research and the change from the all-axes rule.
- [x] **Step 4:** Full verification plus `rojo build`.
- [ ] **Step 5:** Commit `feat(client): per-axis keyboard override wiring and HUD axes tag`.
