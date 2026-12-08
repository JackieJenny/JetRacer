# Keyboard Flight Controls Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** WASD/QE direct stick control that bypasses the mouse-aim instructor while held, with the mouse free-looking. On release the instructor flies toward the aim. Throttle moves to Left Shift/Left Ctrl and the limiter override to Space, and the HUD gets a MANUAL tag.

**Architecture:** A pure `KeyboardStick` module ramps three stick axes from key states and reports whether manual is active. `InputReader` reads keys, and `JetController` chooses keyboard or instructor `StickInputs`. The aim orientation keeps following the mouse in both modes.

**Tech Stack:** Luau, Rojo, Lune, StyLua, Selene, luau-analyze.

**Spec:** `docs/superpowers/specs/2026-12-08-keyboard-controls-design.md`

## Global Constraints

- All `CLAUDE.md` rules apply, including "What to test": unit-test only the ramp and manual-mode logic. No tests for key wiring or UI.
- Key map:
  - W = pitch −1 (nose down), S = pitch +1 (nose up);
  - A = roll −1, D = roll +1;
  - Q = yaw −1, E = yaw +1;
  - Left Shift = throttle up, Left Ctrl = throttle down, at 0.5 per second (existing rate);
  - Space (hold) = limiter override;
  - R = respawn (unchanged).
- Ramp: each axis moves toward its key target (−1, 0 or +1) at **4 per second** when a key on that axis is held, and returns toward 0 at **6 per second** when none is. If both keys on an axis are held, the target is 0.
- Manual is active while any of W, A, S, D, Q or E is held. When it isn't, the instructor drives, and the ramped axes keep decaying to 0 so re-entering starts from centre.
- Throttle and override come from `InputReader` in both modes and are passed through unchanged.
- Chat typing must not fly the jet: ignore keys while a TextBox has focus (`UserInputService:GetFocusedTextBox()`).

## Review Focus

1. **Frame-rate independence of the ramp.** A large dt never overshoots ±1 or 0. Owner: Task 1.
2. **Both keys on one axis held.** The target is 0, not stuck at one side. Owner: Task 1.
3. **Release while an axis is mid-ramp.** It decays to exactly 0 without crossing zero. Owner: Task 1.

---

### Task 1: KeyboardStick (pure)

**Files:** Create `src/shared/Control/KeyboardStick.luau` and `tests/shared/KeyboardStick.spec.luau`.

**Interfaces — Produces:**
- `type KeyStates = { pitchDown: boolean, pitchUp: boolean, rollLeft: boolean, rollRight: boolean, yawLeft: boolean, yawRight: boolean }`
- `type AxisState = { pitch: number, roll: number, yaw: number }`
- `KeyboardStick.initial(): AxisState`
- `KeyboardStick.advance(axes: AxisState, keys: KeyStates, frameSeconds: number): AxisState`
- `KeyboardStick.isManual(keys: KeyStates): boolean`

- [ ] **Step 1: Failing tests:**
  - S held for 0.1 s gives pitch 0.4; for 1 s, pitch 1 (clamped).
  - W held gives a negative pitch.
  - From pitch 1 with nothing held, after 0.1 s it is 0.4; after 1 s it is 0 exactly and never below.
  - Both A and D held, starting from roll 0.5, decays toward 0.
  - One `advance` with dt = 10 lands on the target exactly.
  - `isManual` is false with no keys and true with only Q.
- [ ] **Step 2:** Run `lune run tests/run`. Expected: FAIL. Implement. Run full verification. Expected: PASS and clean.
- [ ] **Step 3:** Commit `feat(control): keyboard stick ramping and manual-mode rule`.

### Task 2: Input, controller and HUD wiring, plus docs

**Files:** Modify `src/client/Input/InputReader.luau`, `src/client/Jet/JetController.client.luau`, `src/client/UI/Hud.luau`, `docs/playtest/m1-checklist.md` and `docs/decisions/m1-rulings.md`.

**Interfaces:**
- **Consumes:** Task 1.
- **Produces:**
  - `InputReader:keyStates(): KeyboardStick.KeyStates`, which returns all false while a TextBox is focused;
  - the throttle keys are LeftShift and LeftControl;
  - the override key is Space;
  - `Hud:update` gains a `manual: boolean` in its controls table.

- [ ] **Step 1: InputReader:** change the key constants per Global Constraints and add `keyStates()`. The mouse keeps rotating the aim orientation every frame in both modes.
- [ ] **Step 2: JetController.** Each frame:
  - advance the `KeyboardStick` axes with `input:keyStates()`;
  - if `isManual`, the inputs are `{ pitch, roll, yaw, throttle = input:throttle(), limiterOverride = input:overrideHeld() }`; otherwise they come from `MouseAimInstructor.compute` as now;
  - reset the axes on respawn.
- [ ] **Step 3: Hud:** add a "MANUAL" tag near the OVERRIDE label, shown while manual.
- [ ] **Step 4: Docs:**
  - Update the checklist controls: W/S pitch, A/D roll, Q/E yaw, Shift/Ctrl throttle, Space override.
  - Add a check 1.10 "Keyboard flight and free look": keys fly the jet; the mouse looks around; MANUAL shows; on release the jet turns toward the camera direction; typing in chat doesn't fly the jet.
  - Replace every "Shift" override mention with "Space".
  - Add an "M1.3 owner changes" entry to the rulings doc.
- [ ] **Step 5:** Full verification plus `rojo build`.
- [ ] **Step 6:** Commit `feat(client): WASD/QE manual flight with free look, Shift/Ctrl throttle, Space override`.
