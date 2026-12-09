# Speed Feel Camera Implementation Plan

**Goal:** FOV that reacts to speed and acceleration, and speed streaks that stand in for motion blur.

**Spec:** `docs/superpowers/specs/2026-12-09-speed-feel-camera-design.md`

## Global Constraints

- Purely visual. No change to the flight model, `StickInputs` or anything the server validates.
- `CLAUDE.md` rules apply: no comments, `--!strict`, StyLua, Selene with 0 warnings. Verification: `stylua --check src`, `selene src`, `lune run tests/run`, `rojo build -o build/m1.rbxl`.

### Task 1: Pure speed-feel maths

**Files:** Create `src/shared/Camera/SpeedFeel.luau`, `tests/shared/SpeedFeel.spec.luau`.

- [x] Write failing tests: accelerating widens and slowing narrows the FOV; the +6° and −5° caps hold; the speed part is 70° at rest and 80° from Mach 1; the kick settles toward its target with no overshoot and is near the target after 0.5 s; streak strength is 0 below 150 m/s, rises with speed and closeness to terrain, and stays within 0 to 1.
- [x] Implement `fieldOfViewDegrees`, `kickTargetDegrees`, `initialKick`, `stepKick` (using `CriticalDamping`) and `streakStrength`, with all numbers in one config table.
- [x] `lune run tests/run`: all pass.

### Task 2: Camera FOV kick

**Files:** Modify `src/client/Camera/ChaseCamera.luau`, `src/client/Jet/JetController.client.luau`.

- [x] `JetController` measures along-track acceleration from consecutive simulation steps, (airspeed − previous step airspeed) / `Simulator.TIMESTEP`. It is zero on respawn and crash.
- [x] `ChaseCamera` keeps a kick state, resets it on `reset`, and sets the FOV with `SpeedFeel.fieldOfViewDegrees`.

### Task 3: Speed streaks (built, then removed by owner decision, 2026-12-09)

**Files:** Create `src/client/UI/SpeedStreaks.luau`; modify `JetController`.

- [x] A `ScreenGui` under the HUD (lower `DisplayOrder`) with 28 thin frames that move outward through the outer ring of the screen. Opacity, length and speed scale with the eased strength. The ScreenGui is disabled when the strength is near zero.
- [x] `JetController` drives it every frame from `SpeedFeel.streakStrength`, using zero while crashed.

### Task 4: Verify and hand over

- [x] Speed streaks removed: `SpeedStreaks.luau`, `SpeedFeel.streakStrength` and its tests, and the wiring in `JetController`.
- [x] Full verification as above.
- [ ] Owner playtest with the checklist from the spec.
