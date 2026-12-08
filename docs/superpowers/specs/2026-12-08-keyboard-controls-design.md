# Keyboard Flight Controls with Free Look — Design

Date: 2026-12-08
Status: Approved by owner (2026-12-08)
Builds on: the M1 spec §8.3 (mouse-aim instructor) and its non-goal "manual controls later".

## Intent

War Thunder-style mixed controls. Mouse aim still works as it does now. Holding flight keys flies the jet directly, and while you do, the mouse only moves the camera, so you can look around. When you let go of the keys, the jet turns toward wherever the camera is looking.

## Owner decisions

- **Keys:** WASD fly the jet directly while held. The mouse is freed to look around while they are held.
- **Release:** when the keys are released, the jet turns toward where the camera is looking. The instructor resumes toward the current aim direction.
- **Throttle:** Left Shift increases it and Left Ctrl decreases it.

## Builder's proposals (owner to confirm)

- **Key map:**
  - W = nose down, S = nose up (pull back), the usual flight-sim convention;
  - A/D = roll left/right;
  - Q/E = yaw left/right.
- **Limiter override moves to Space (hold).** Left Shift is now throttle, so the override needs a new key. R stays respawn.
- **Throttle:** Left Shift and Left Ctrl ramp the throttle at the current rate, 0.5 per second, and replace Z/X and the old W/S throttle.
- **Manual mode:** while any of W, A, S, D, Q or E is held, all three stick axes come from the keys. An axis with no key held returns to centre. The instructor is bypassed.
- **Smoothing:** key input is ramped, not instant. Each axis moves toward ±1 at 4 per second and returns to 0 at 6 per second, so a tap doesn't slam the stick. The fly-by-wire limits and the Space override behave exactly as with the mouse.
- **Camera:** the camera always follows the aim orientation. The mouse rotates the aim at all times, so in manual mode the mouse is free look. On release the instructor steers toward that same aim, which gives the owner's "turn toward where the camera is looking" with no extra state.
- **HUD:** shows a small "MANUAL" tag while keys are in control.

## Approaches considered

| Approach | Trade-off | Chosen? |
|---|---|---|
| **Aim keeps following the mouse; keys bypass the instructor; release resumes the instructor toward the aim** | Simplest, and it matches the release behaviour directly | ✅ |
| Separate free-look camera that snaps back on release | More state; the release behaviour would need a re-aim step | ✗ |
| Keys add to the instructor's output | Fights the instructor; muddy feel | ✗ |

## How it's built

- **Pure key-to-stick logic:** `src/shared/Control/KeyboardStick.luau` holds the per-axis ramping and the "any key held means manual" rule. It is unit-tested only for the ramp and release behaviour, per the testing rule.
- **Input:** `InputReader` reads the new keys and the new throttle keys, and moves the override to Space.
- **Controller:** `JetController` picks keyboard stick inputs when manual, and instructor inputs otherwise.
- **HUD:** a "MANUAL" tag.
- **Unchanged:** the shared simulation, fly-by-wire and `StickInputs`. This is the input-source swap the M1 spec planned for.

## Non-goals

Joystick or gamepad support, rebindable keys, and a mouse-joystick mode.
