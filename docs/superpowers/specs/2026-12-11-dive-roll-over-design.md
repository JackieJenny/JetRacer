# Dive roll-over, cockpit roll lag and manual bank hold: design

Date: 2026-12-11. Status: requested by the owner ("add these changes", then "just dive in"), with the builder's calls listed below.

## Intent

Big dives shouldn't be flown on negative G. Small corrections below the nose should still be a gentle push with the wings where they are. The cockpit view should feel less jarring during fast rolls. A bank set with A/D should stay put for a moment after the key is released, instead of the instructor snapping it back at once.

## What changes

### 1. Dive threshold with hysteresis (owner decision, 2026-12-11; replaces part of the 2026-12-10 push-band decision)

The push band stays: aims within 40° either side of straight down, as seen along the nose.

- Inside the band, with the aim **20° or less** off the nose, the instructor pushes, as before. It only rolls to bring the belly toward the aim.
- Inside the band, with the aim **more than 20°** off the nose, the instructor goes into **roll-over**. It rolls the canopy toward the aim (half a roll for an aim straight below) and pulls, the same way it handles any other aim.
- Roll-over **stays on until the aim is within 8° of the nose**. Between 8° and 20°, the instructor keeps doing whatever it was already doing, so an aim sitting near 20° can't flip it back and forth.
- Once the nose is within 8°, the existing blend toward the horizon rolls the jet upright again. That blend is the auto-level near the centre, and it's unchanged.

The instructor now carries one bit of memory, `rollingOverForDive`, from one frame to the next. It stays pure: memory in, memory out.

### 2. Auto-level near the centre: already there, no change

When the aim is within 8° of the nose, roll already blends toward wings level (`AIM_ROLL_FULL_AUTHORITY_ANGLE_RAD`).

### 3. Cockpit camera roll lag

The cockpit camera's up vector follows the jet's up through a critically damped spring (`CriticalDamping`), rather than being locked to it. It still looks along the aim. The spring snaps to the jet on respawn and when switching into cockpit view.

### 4. Pitch-down head tilt: already there, no change

The cockpit camera looks along the aim, not the nose, so it already leads the nose fully when the aim drops.

### 5. A/D bank hold

A/D still override roll directly. After a roll key is released, the keys keep full roll authority for a short hold, with the key value easing to zero, so the jet holds its bank. Only then does authority fade back to the instructor at the existing rate. Pitch and yaw keys are unchanged.

## Builder's calls

- Roll-over enter angle **20°** and exit angle **8°**. The request gave 15–20° for entry and 8° for exit.
- Cockpit roll spring: **30 rad/s**. In a steady roll the view trails the jet by about 2/ω ≈ 0.067 s, which is about 15° at the F-16's full roll rate.
- Bank hold after releasing A/D: **0.75 s**.

## Tests (per CLAUDE.md)

- Instructor: a 15° dive pushes without rolling; a 30° dive rolls; the hysteresis keeps roll-over on at 15° and turns it off at 5°. Closed loop: a 15° dive never goes inverted; a 30° dive goes inverted and ends upright on the aim.
- The 2026-12-10 test "closed loop dives onto an aim 30 degrees below level without rolling inverted" is replaced, because this owner decision changes what it checks.
- KeyboardStick: roll holds its bank through the hold, then blends back. Pitch and yaw release as before. The existing roll-release tests are updated for the hold.
- Camera lag is glue, so it's checked in the playtest.

## Non-goals

No change to the flight model, the FBW limits or the chase camera.
