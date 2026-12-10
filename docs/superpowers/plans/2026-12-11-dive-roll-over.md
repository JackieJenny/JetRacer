# Dive Roll-Over Implementation Plan

**Spec:** `docs/superpowers/specs/2026-12-11-dive-roll-over-design.md`

## Global Constraints

- Follow `CLAUDE.md`: no comments, `--!strict`, named constants with units. `Control` modules stay pure.
- Verification: `stylua --check src tests`, `selene src`, `lune run tests/run.luau`, `rojo build -o build/m1.rbxl`.

### Task 1: Instructor dive roll-over with hysteresis

- [ ] Tests first in `tests/shared/MouseAimInstructor.spec.luau`: 15° dive pushes, 30° dive rolls, hysteresis holds at 15° and releases at 5°, closed-loop 15° dive never inverts, closed-loop 30° dive inverts and ends upright on aim. Replace the old 30° no-invert test.
- [ ] `MouseAimInstructor.compute(state, aim, throttle, airbrake, config, memory) -> (StickInputs, Memory)` with `MouseAimInstructor.initialMemory()`. Update the callers: `JetController` (reset on respawn and crash), `Handling.spec`, `MouseAimInstructor.spec`.

### Task 2: A/D bank hold

- [ ] Tests first in `tests/shared/KeyboardStick.spec.luau`: roll holds its bank (output 0, full authority) for 0.75 s after release and then blends back; pitch releases with no hold. Update the existing roll-release tests to go through the hold first.
- [ ] `AxisMix.releaseHoldSecondsRemaining`; roll's hold is 0.75 s, pitch and yaw 0.

### Task 3: Cockpit camera roll lag

- [ ] `CockpitCamera` smooths the jet's up with `CriticalDamping` (30 rad/s); `reset()` on respawn and on switching into cockpit view.

### Task 4: Verify and write the playtest checklist
