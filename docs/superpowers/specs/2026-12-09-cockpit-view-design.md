# Cockpit View: Design

Date: 2026-12-09
Status: approved by owner
Changes: lifts the M1 spec §3 non-goal "Cockpit view" (owner decision). Adds a second camera beside the §8.8 chase camera. Purely visual: nothing here touches the flight model, the inputs or anything the server validates.

## Intent

Immersion. The player can fly from the pilot's seat instead of behind the jet.

## Goals

- A cockpit camera the player can switch to and from at any time.
- The view is from the pilot's seat and steers exactly like the chase camera (owner decision, 2026-12-10).
- Mouse-aim steering keeps working: the aim reticle stays on screen in hard turns.

## Non-goals

- An in-world heads-up display on the canopy glass. The screen HUD stays as it is.
- Cockpit instruments or a detailed cockpit.
- Other players' cockpits.
- A separate free-look key.

## Anti-goals

- Losing the reticle off screen during normal hard turns (steering blind).

## Approaches

| Approach | Trade-off | Decision |
|---|---|---|
| A. Head fixed to the jet | Most pilot-like; the reticle leaves the screen in hard turns | ✗ |
| B. Head follows the aim fully (War Thunder mouse-aim cockpit) | Easy steering; same mouse feel as the chase camera | **Owner picked (2026-12-10)** |
| C. Head turns part of the way toward the aim, within neck limits | Keeps the roll and nose of A and the reticle on screen; more tuning | First pick; dropped after playtest |

| Cockpit geometry | Trade-off | Decision |
|---|---|---|
| 1. Simple cockpit from parts in code | Quick, needs no art; blocky | **Owner picked** |
| 2. Imported cockpit mesh | Best looking; needs a model found or made | Later |
| 3. Thin canopy frame only | Cleanest view; little sense of sitting in a jet | ✗ |

## Design

### Switching (builder's call, stated to owner)

- **V** switches between chase view and cockpit view.
- The game starts in chase view.
- A reset or crash keeps the current view.

### Head movement (owner decision, changed 2026-12-10)

Owner first picked C. After playtesting, the mouse control felt broken, and the owner changed it to: **exactly the chase camera's behaviour, from the cockpit.**

- The camera sits at the pilot's eye: above the fuselage top and forward of the wing. Its position moves with the jet's pose.
- Its orientation is the mouse aim orientation, unsmoothed, as in the chase camera. The cockpit frame swings around the view as the jet catches up with the aim.
- It rolls with the jet (owner request, 2026-12-10). It looks along the aim direction, with its up taken from the jet's up, so the horizon tilts as the jet rolls. When the aim points within about 2.6° of the jet's up or down axis, the camera falls back to the aim's own roll, because the jet's up gives no roll there.
- Mouse movement is read in the camera's frame (owner request, 2026-12-10). Each mouse delta is turned by the camera's roll relative to the aim before it rotates the aim, so moving the mouse right always moves the aim right on screen. Chase view doesn't roll, so it is unchanged. Input uses the camera's up from the previous frame.
- The eye position is a named constant.

### Cockpit geometry (owner picked 1)

- Canopy frame (bows and rails), the top of the dash and a nose section, built from parts in code alongside the jet parts in `JetModel`.
- They belong to the jet model, so they also show in chase view and hide on a crash with the rest of the jet.
- The camera does not depend on how the cockpit is built, so a mesh can replace the parts later.
- No part may sit between the eye and the forward view except the frame itself. The fuselage must not enclose the eye.

### Unchanged

The HUD, the aim reticle and nose marker (projected through whichever camera is active), the speed field-of-view kick, the colour boost, the controls, the flight model and the server.

## Tests

Only the mouse-in-view maths (`AimOrientation.rotateByMouseInView`): unrolled view matches plain mouse rotation, the signs in a view rolled 90° right, and the fallback when the view's up lies along the aim. The camera itself is glue, checked in the playtest.

## Left to the builder

Exact eye position, part sizes and colours, module names, and how the controller switches between the two cameras.

## Playtest

1. Press V in flight: the view moves to the seat and back without a jump in steering.
2. Level flight: the nose and canopy frame are visible; the horizon is level.
3. Roll: the view rolls with the jet; the horizon tilts and the cockpit frame stays level on screen.
4. Hard turn with the mouse: the view follows the mouse exactly as in chase view, and the cockpit frame swings around it.
5. Crash and R: the view stays in cockpit mode after the reset.
6. Chase view: the canopy shows on the jet and nothing else changed.
