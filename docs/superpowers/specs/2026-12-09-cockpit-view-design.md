# Cockpit View: Design

Date: 2026-12-09
Status: approved by owner
Changes: lifts the M1 spec §3 non-goal "Cockpit view" (owner decision). Adds a second camera beside the §8.8 chase camera. Purely visual: nothing here touches the flight model, the inputs or anything the server validates.

## Intent

Immersion. The player can fly from the pilot's seat instead of behind the jet.

## Goals

- A cockpit camera the player can switch to and from at any time.
- The view feels anchored to the jet: it rolls and pitches with the airframe and shows the nose and canopy.
- Mouse-aim steering keeps working: the aim reticle stays on screen in hard turns.

## Non-goals

- An in-world heads-up display on the canopy glass. The screen HUD stays as it is.
- Cockpit instruments or a detailed cockpit.
- Other players' cockpits.
- A separate free-look key.

## Anti-goals

- Losing the reticle off screen during normal hard turns (steering blind).
- A view that feels like a floating camera with a cockpit pinned to it.

## Approaches

| Approach | Trade-off | Decision |
|---|---|---|
| A. Head fixed to the jet | Most pilot-like; the reticle leaves the screen in hard turns | ✗ |
| B. Head follows the aim fully (War Thunder mouse-aim cockpit) | Easy steering; feels like a floating camera | ✗ |
| C. Head turns part of the way toward the aim, within neck limits | Keeps the roll and nose of A and the reticle on screen; more tuning | **Owner picked** |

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

### Head movement (owner picked C)

- The eye sits at the pilot's position: above the fuselage top and forward of the wing. It moves, rolls and pitches with the jet's pose.
- The aim direction is expressed in the jet's body frame as a yaw and pitch angle from the nose.
- The head's target angles are a fixed fraction of those angles, clamped to neck limits. Starting values, tuned in playtest: fraction about 0.7; yaw ±100°; pitch 30° down to 70° up.
- The head eases toward its target with the critically damped smoothing the chase camera already uses (`CriticalDamping`).
- The head does not roll relative to the jet.
- The fraction, limits, smoothing frequency and eye position are named constants.
- The head-angle maths (body-frame angles, fraction, clamping) is pure and lives in `src/shared/Camera/`, so it can be tested.

### Cockpit geometry (owner picked 1)

- Canopy frame (bows and rails), the top of the dash and a nose section, built from parts in code alongside the jet parts in `JetModel`.
- They belong to the jet model, so they also show in chase view and hide on a crash with the rest of the jet.
- The camera does not depend on how the cockpit is built, so a mesh can replace the parts later.
- No part may sit between the eye and the forward view except the frame itself. The fuselage must not enclose the eye.

### Unchanged

The HUD, the aim reticle and nose marker (projected through whichever camera is active), the speed field-of-view kick, the colour boost, the controls, the flight model and the server.

## Tests

Only the head-angle maths: body-frame conversion signs (left/right, up/down), the fraction, and clamping at each limit. The cockpit's look and the camera wiring are checked in the playtest.

## Left to the builder

Exact eye position, part sizes and colours, module names, and how the controller switches between the two cameras.

## Playtest

1. Press V in flight: the view moves to the seat and back without a jump in steering.
2. Level flight: the nose and canopy frame are visible; the horizon is level.
3. Roll: the canyon rolls around you; the frame stays put.
4. Hard turn with the mouse: the head turns into the turn and the reticle stays on screen.
5. Crash and R: the view stays in cockpit mode after the reset.
6. Chase view: the canopy shows on the jet and nothing else changed.
