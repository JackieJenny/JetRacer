# Keyboard Flight Controls with Free Look — Design

Date: 2026-12-08 · Revised 2026-12-09 (per-axis override)
Status: Approved by owner (2026-12-08). Revision 2026-12-09 approved in principle; the details below are the builder's proposal.
Builds on: the M1 spec §8.3 (mouse-aim instructor) and its non-goal "manual controls later".

## Intent

War Thunder-style mixed controls. Mouse aim works as it does now. A held flight key takes over **only its own axis**, and the instructor keeps flying the other axes toward the aim. The mouse keeps moving the aim the whole time, so it also works as free look. When you let go, the jet turns back toward the aim.

## Revision 2026-12-09: per-axis override

**Why:** the first version handed all three axes to the keys as soon as any key was held, so the instructor stopped completely. That isn't how War Thunder works. Research (summary below) shows each key overrides only its own axis. The classic move is to bank with A/D while the instructor pulls toward the mouse. With the all-axes rule, the nose stops tracking the mouse the moment you touch a roll key.

**What War Thunder does (research summary, 2026-12-09):**
- In mouse aim the instructor always flies the plane. The mouse only sets the target, while keys move the control surfaces directly. The instructor's protections (AoA and G limits) stay on.
- Keys override per axis. Holding A/D overrides roll while pitch and yaw keep following the mouse.
- The aim point stays absolute. It isn't moved by key input, and on release the plane flies back to it (the "snap back"). Players treat this as intended.
- Free look is a separate hold key (C). It isn't triggered by flight keys.
- Sources: War Thunder wiki "How the Instructor Works"; forum threads on free-look/keyboard interaction and on "Maneuver Mode" roll override; a player report that axis blending changed in update 2.55.1.72 (unconfirmed).

**What changes:** only the rule for choosing between keys and the instructor, plus the hand-over smoothing. The key map, ramps, throttle and boost (M1.7), Space override, camera and fly-by-wire limits are unchanged.

## Owner decisions

- **Keys:** WASD/QE fly the jet directly while held. The mouse keeps moving the aim, which is also the camera direction.
- **Release:** when keys are released, the jet turns toward where the camera is looking. The instructor resumes toward the current aim direction.
- **Throttle:** Left Shift increases it and Left Ctrl decreases it. *(Superseded by M1.7: throttle is on the scroll wheel and Left Shift is boost.)*
- **Per-axis override (2026-12-09):** a key takes only its own axis, as in War Thunder.

## Builder's proposals (owner to confirm)

- **Key map (unchanged):**
  - W = nose down, S = nose up (pull back);
  - A/D = roll left/right;
  - Q/E = yaw left/right.
- **Limiter override:** Space (hold). R stays respawn.
- **Throttle and boost:** unchanged from M1.7 (scroll wheel throttle, hold Left Shift to boost). Both pass through untouched by the keyboard mixing.
- **Per-axis authority (revised):** each axis (pitch, roll, yaw) has its own *key authority* from 0 to 1. The stick sent to fly-by-wire on that axis is `instructor × (1 − authority) + key × authority`.
  - **Key pressed on an axis** (either key, or both): authority goes to 1 straight away. The key value is **seeded from that axis's last output** and then ramps toward the key target at 4 per second, as now. Seeding means pressing a key never makes the stick jump: it carries on from where the instructor had it.
  - **No key on an axis:** authority falls toward 0 at 6 per second (about 0.17 s), and the key value decays toward 0 at 6 per second, as now. The axis blends back to the instructor without a step.
  - **Re-press during the blend:** it seeds from the current blended output again, so there's still no jump.
  - Both keys on one axis held still count as "held", with target 0: the player is centring that axis by hand.
- **Instructor:** no change. It is computed every frame for all three axes, and only the blend decides how much of each is used. Its pitch command already scales with how well the lift vector lines up with the aim (`cos(rollError)`). So while the player rolls with A/D, the instructor pulls harder as the bank lines up with the aim, which is the War Thunder "bank, then pull" feel.
- **Smoothing and limits:** fly-by-wire limits and the Space override apply to the blended stick, exactly as with the mouse.
- **Camera:** always follows the aim orientation, and the mouse rotates the aim at all times. No separate free-look key in this version (see non-goals).
- **HUD:** the MANUAL tag shows which axes the keys hold, for example `MANUAL ROLL` or `MANUAL PITCH ROLL`. It is hidden when no key is held.

## Approaches considered

| Approach | Trade-off | Chosen? |
|---|---|---|
| **Per-axis authority with seeding and a blend back to the instructor** | Matches War Thunder; no stick jumps on press or release; small amount of extra state per axis | ✅ (2026-12-09) |
| Per-axis hard switch (key axis = keys, others = instructor), no blending | Simplest, but the stick jumps on press and release | ✗ |
| Any key takes all three axes (original version) | Simple, but the nose stops tracking the mouse when you only want to roll | ✗ (replaced) |
| Keys add to the instructor's output | The instructor fights the player; muddy feel | ✗ |
| Separate free-look camera that snaps back on release | More state; could come later as its own key | ✗ for now |

## How it's built

- **Pure mixing logic:** `src/shared/Control/KeyboardStick.luau` keeps the per-axis key value, authority and last output, and blends with the instructor's stick. Unit-tested per the testing rule: ramps, seeding, the blend back, and the huge-dt case. During the blend back both the key value and the authority fall at 6 per second, so one frame's output step is at most `6 × dt × (|key − instructor| + 1)`: continuous, finished in about 0.17 s.
- **Input:** `InputReader` unchanged.
- **Controller:** `JetController` computes the instructor's stick every frame and passes it through `KeyboardStick` to get the final stick.
- **HUD:** the MANUAL tag lists the axes held.
- **Unchanged:** the shared simulation, fly-by-wire, `StickInputs` and `MouseAimInstructor`.

## Things to playtest

- **Snap back:** after a long manoeuvre on keys, the jet turns hard back toward an aim point that may now be far away. War Thunder keeps this as a feature. If it feels too sharp, options for later are: a "recentre aim on nose" key, or slowing the hand-off on large aim errors.
- **Roll against the aim:** while holding A/D away from the aim, the instructor's pitch falls back to holding 1 g, so the nose won't pull. That's expected, but check that it feels right.
- **Yaw:** the instructor's yaw is capped at 0.3 stick. Holding Q/E gives full rudder, which may be much stronger than the player is used to.

## Non-goals

Joystick or gamepad support, rebindable keys, a mouse-joystick mode, and a separate free-look key (War Thunder's C) for now.
