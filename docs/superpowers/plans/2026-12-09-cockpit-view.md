# Cockpit View Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A cockpit camera, toggled with V, whose head sits at the pilot's eye, moves with the jet and turns part of the way toward the mouse aim within neck limits, plus a simple canopy and dash built from parts.

**Architecture:** The head-angle maths is a pure shared module (`CockpitHead`), tested under Lune. A client `CockpitCamera` places the camera from the jet's interpolated pivot and the smoothed head angles. The FOV kick and viewport projection move out of `ChaseCamera` so both cameras share them. `JetModel` gains canopy and dash parts. The controller switches cameras on V.

**Tech Stack:** Luau (`--!strict`), Rojo, Lune for tests, StyLua, Selene.

**Spec:** `docs/superpowers/specs/2026-12-09-cockpit-view-design.md`

## Global Constraints

- CLAUDE.md applies: no comments, `--!strict` first line, Luau types on module boundaries, named constants, no dead code.
- `src/shared` stays pure: no Instances, services, `task`, randomness or clock.
- Head tuning starting values: aim fraction `0.7`; yaw limit `±100°`; pitch limit `30°` down, `70°` up; follow angular frequency `8` rad/s (same as the chase camera).
- Yaw is positive to the pilot's left, pitch positive up (matches `AimOrientation.fromDirection`: rotation about body up, then body right).
- V toggles the view; the game starts in chase view; resets keep the current view.
- Purely visual: no change to the flight model, `StickInputs`, server or anything recorded.
- Verification: `stylua --check src`, `selene src`, `lune run tests/run`, `rojo build -o build/m1.rbxl`.

## Review Focus

- Aim straight up or down in the jet's body frame (no horizontal component): yaw must be 0, not ±180° clamped to a full head turn. Test in Task 1.
- Aim directly behind the jet: yaw flips between +100° and −100° as the aim crosses the tail. Accepted; smoothing makes it a swing, not a snap. Checked in the playtest.
- Switching views mid-flight: the newly active camera must start at its target, not swoop from stale smoothing state. Task 4 resets the camera being switched to.
- Cockpit parts must never collide, be raycast or touched: they go through the existing `newJetPart` (CanCollide, CanQuery, CanTouch false), so the proximity sensor and collision sweep ignore them.
- Crash in cockpit view: the canopy hides with the jet and the camera holds at the frozen pose until the reset.

---

### Task 1: Pure head-angle maths

**Files:**
- Create: `src/shared/Camera/CockpitHead.luau`
- Test: `tests/shared/CockpitHead.spec.luau`

**Interfaces:**
- Consumes: `Quat` (`inverseRotate`, `fromAxisAngle`, `multiply`, `forward`), `Vec3`, `CriticalDamping.step`.
- Produces:
  ```lua
  export type HeadAngles = { yawRadians: number, pitchRadians: number }
  export type HeadTuning = {
      aimFraction: number,
      maxYawRadians: number,
      maxPitchDownRadians: number,
      maxPitchUpRadians: number,
  }
  export type HeadState = { angles: HeadAngles, yawRateRadiansPerSecond: number, pitchRateRadiansPerSecond: number }
  CockpitHead.TUNING: HeadTuning
  CockpitHead.targetAngles(jetOrientation: Quat.Quat, aimDirection: Vec3.Vec3, tuning: HeadTuning): HeadAngles
  CockpitHead.step(state: HeadState?, target: HeadAngles, frameSeconds: number): HeadState
  CockpitHead.lookRotation(angles: HeadAngles): Quat.Quat
  ```
  `tuning` is a parameter so tests can reach the up limit, which the default fraction (0.7 × 90° = 63°) never reaches.

- [ ] **Step 1: Write the failing tests** in `tests/shared/CockpitHead.spec.luau` (requires as in `AimOrientation.spec.luau`; tolerance `1e-9`; `FRACTION = 0.7`):
  - `aim along the nose gives zero head angles`: identity jet, aim `(0,0,-1)` → yaw 0, pitch 0.
  - `aim to the left turns the head left by the aim fraction`: aim 30° left `(-sin30°, 0, -cos30°)` → yaw `0.7·30°`, pitch 0.
  - `aim to the right turns the head right`: mirrored → yaw `−0.7·30°`.
  - `aim above the nose tilts the head up and below tilts it down`: 20° up → pitch `0.7·20°`; 20° down → `−0.7·20°`.
  - `angles are measured in the jet's body frame`: jet `fromAxisAngle((0,1,0), 90°)` (nose points world −x), aim world `(0,0,-1)` → yaw `−0.7·90°`.
  - `yaw clamps at the neck limit`: aim 170° left → yaw exactly `100°`; 170° right → `−100°`.
  - `pitch clamps at the down limit`: aim 60° down → pitch `−30°`.
  - `pitch clamps at the up limit`: tuning copy with `aimFraction = 1`, aim 80° up → pitch `70°`.
  - `aim straight up in the body frame gives zero yaw`: aim `(0,1,0)`, identity jet → yaw 0, pitch `63°`.
  - `first step starts at the target`: `step(nil, target, 1/60).angles` equals target and both rates are 0.
  - `look rotation turns the view the way the angles say`: `Quat.forward(lookRotation({yaw 90°, pitch 0}))` ≈ `(-1,0,0)`; `lookRotation({0, 30°})` forward ≈ `(0, sin30°, -cos30°)`.

- [ ] **Step 2: Run** `lune run tests/run`. Expected: fails on the missing module.

- [ ] **Step 3: Implement `CockpitHead`.** Body direction `d = Quat.inverseRotate(jet, aimDirection)`; horizontal length `h = sqrt(dx²+dz²)`; yaw `atan2(-dx, -dz)`, or 0 when `h` is below a named epsilon; pitch `atan2(dy, h)`. Scale both by `aimFraction`, then clamp. `step` runs `CriticalDamping.step` on `Vec3.new(yaw, pitch, 0)` at 8 rad/s (negative `frameSeconds` treated as 0, as in `ChaseCamera`). `lookRotation` is `fromAxisAngle(up, yaw) * fromAxisAngle(right, pitch)`.

- [ ] **Step 4: Run** `lune run tests/run`. Expected: all pass, including the existing suites.

- [ ] **Step 5: Commit** `feat(camera): cockpit head angles toward the aim within neck limits`.

---

### Task 2: Share the FOV kick and viewport projection

Pure refactor so both cameras use them. No behaviour change in chase view.

**Files:**
- Create: `src/client/Camera/SpeedFieldOfView.luau`, `src/client/Camera/Viewport.luau`
- Modify: `src/client/Camera/ChaseCamera.luau`, `src/client/Jet/JetController.client.luau`

**Interfaces:**
- Produces:
  ```lua
  SpeedFieldOfView.new(camera: Camera): SpeedFieldOfView
  SpeedFieldOfView.reset(self)
  SpeedFieldOfView.update(self, mach: number, accelerationMetersPerSecondSquared: number, frameSeconds: number)
  Viewport.point(camera: Camera, worldPositionStuds: Vector3): Vector2?
  ChaseCamera.update(self, jetPositionStuds: Vector3, aim: Quat.Quat, frameSeconds: number)
  ```
- `ChaseCamera` loses `kick`, the FOV lines and `viewportPoint`; their code moves unchanged into the new modules.

- [ ] **Step 1:** Move the kick state and the two FOV lines into `SpeedFieldOfView`; move `viewportPoint` into `Viewport.point`.
- [ ] **Step 2:** In the controller, create `speedFieldOfView`, reset it in `respawn()`, update it every camera step, and pass `Viewport.point(workspace.CurrentCamera, …)` to `hud:update`.
- [ ] **Step 3: Verify:** `stylua --check src`, `selene src` (0 warnings), `lune run tests/run`, `rojo build -o build/m1.rbxl` all pass.
- [ ] **Step 4: Commit** `refactor(camera): share the speed FOV kick and viewport projection`.

---

### Task 3: Canopy and dash parts

**Files:**
- Modify: `src/client/Jet/JetModel.luau`

**Interfaces:**
- `PartSpec` gains `color: Color3`; existing parts use `BODY_COLOR`, the new ones `COCKPIT_FRAME_COLOR = Color3.fromRGB(45, 48, 52)`.
- Produces: `JetModel.PILOT_EYE_OFFSET_METERS: Vec3.Vec3 = Vec3.new(0, 1.1, -3.5)` (0.3 m above the fuselage top, forward of the wing), for Task 4.

New parts, in the jet's frame (meters, −z forward). Fuselage top is at y = 0.8. Builder may adjust sizes in playtest; these are the start:

| Name | Size (x, y, z) | Offset (x, y, z) |
|---|---|---|
| CanopyRailLeft | 0.08, 0.08, 2.6 | −0.55, 1.0, −3.3 |
| CanopyRailRight | 0.08, 0.08, 2.6 | 0.55, 1.0, −3.3 |
| CanopyBowPostLeft | 0.08, 0.55, 0.08 | −0.55, 1.28, −4.6 |
| CanopyBowPostRight | 0.08, 0.55, 0.08 | 0.55, 1.28, −4.6 |
| CanopyBowTop | 1.18, 0.08, 0.08 | 0, 1.55, −4.6 |
| Glareshield | 1.0, 0.25, 0.6 | 0, 0.85, −4.6 |

The fuselage ahead of the glareshield is the nose; no separate nose part.

- [ ] **Step 1:** Add `color` to `PartSpec` and the parts above to `JET_PART_SPECS`; export `PILOT_EYE_OFFSET_METERS`.
- [ ] **Step 2: Verify:** the four checks pass.
- [ ] **Step 3: Commit** `feat(jet): simple canopy frame and glareshield`.

---

### Task 4: Cockpit camera and V toggle

**Files:**
- Create: `src/client/Camera/CockpitCamera.luau`
- Modify: `src/client/Input/InputReader.luau`, `src/client/Jet/JetController.client.luau`

**Interfaces:**
- Consumes: `CockpitHead` (Task 1), `JetModel.PILOT_EYE_OFFSET_METERS` (Task 3), `WorldSpace.toStuds`, `WorldSpace.rotationCFrame`.
- Produces:
  ```lua
  CockpitCamera.new(camera: Camera): CockpitCamera
  CockpitCamera.reset(self)
  CockpitCamera.update(self, jetPivot: CFrame, jetOrientation: Quat.Quat, aim: Quat.Quat, frameSeconds: number)
  InputReader.consumeViewToggle(self): boolean
  ```

- [ ] **Step 1:** `CockpitCamera.update`: target from `CockpitHead.targetAngles(jetOrientation, Quat.forward(aim), CockpitHead.TUNING)`, smooth with `CockpitHead.step`, then set `camera.CFrame = jetPivot * CFrame.new(WorldSpace.toStuds(PILOT_EYE_OFFSET_METERS)) * WorldSpace.rotationCFrame(CockpitHead.lookRotation(state.angles))` and `CameraType = Scriptable`. `reset` clears the head state. `jetPivot` is the interpolated model pivot; `jetOrientation` is `currentState.orientation` (the head target lagging one sim step is hidden by the smoothing).
- [ ] **Step 2:** `InputReader`: `VIEW_TOGGLE_KEY = Enum.KeyCode.V`, latched in `InputBegan` like restart, `consumeViewToggle()` like `consumeRestart()`. `reset` does not clear it, so the view survives resets.
- [ ] **Step 3:** Controller: `type CameraView = "chase" | "cockpit"`, starts `"chase"`. In `onCameraStep`, on `input:consumeViewToggle()` flip the view and `reset()` the camera being switched to; then update only the active camera. `respawn()` resets both.
- [ ] **Step 4: Verify:** the four checks pass.
- [ ] **Step 5: Commit** `feat(camera): cockpit view on V with the head turning toward the aim`.
- [ ] **Step 6:** Hand the owner the spec's playtest list, plus: tune `aimFraction`, the limits and the eye position if the frame blocks the view or the reticle still leaves the screen.
