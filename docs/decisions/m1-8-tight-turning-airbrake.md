# M1.8: tighter turning, and Space becomes an airbrake

Owner change, 2026-12-09. Spec: `docs/superpowers/specs/2026-12-09-tight-turning-airbrake-design.md`. Plan: `docs/superpowers/plans/2026-12-09-tight-turning-airbrake.md`.

## What changed

| | Was | Now |
|---|---|---|
| Space | limiter override (direct stick-to-surface, could stall and depart) | **airbrake**: drag coefficient 0.4 × q × S, and while held the caps rise to +20 G / 35° AoA |
| Normal G cap | +9 / −3 | +12 / −4 |
| Normal AoA cap | 25° | 28° |
| Roll-rate command | 4 rad/s | 5.5 rad/s |
| Control-surface rate | 60°/s | 120°/s |
| Lift | F-16 table | table × 1.4 (`liftScale`); induced drag still uses the unscaled table lift |
| Pitch / roll control power | 0.55 / 0.08 | 0.8 / 0.11 |
| `flightModelVersion` | 1 | 2 |

Instructor gains are unchanged (see the rulings below). Damage numbers are unchanged: onset +15 / −5 G, 10% per G per second, proximity rules as before.

## Measured (headless sim, instructor flying, 1,000 m, full throttle)

| | Before | After |
|---|---|---|
| 180° turn from 150 m/s | 9.2 s | 7.0 s |
| 180° turn from 250 m/s | 9.4 s | 7.1 s |
| 180° turn from 250 m/s with the airbrake | — | 6.6 s, ending near 89 m/s; radius about 190 m against about 520 m without it |
| Nose onto an aim 60° right, 250 m/s | 4.3 s | 3.6 s |
| Nose onto an aim 30° right, 150 m/s | 3.7 s | 2.5 s |
| Straight-line airbrake at full burner, 250 m/s for 4 s | — | about 177 m/s |
| Braked full pull, peak G at 250 / 300 / 350 m/s | — | 14.5 / 16.6 / 18.1 G (lift-limited at 35° AoA; damage about 0 / 11 / 29% per pull) |

## Rulings (calls made during the build)

1. **The airbrake AoA cap is 35°, not the 40° first discussed.** The F-16 lift table peaks at 35°, so a higher cap would let the brake stall the jet.
2. **Induced drag uses the unscaled lift.** `liftScale` adds lift without adding induced drag, so it reads as a more efficient wing. With induced drag on the scaled lift, sustained turns bled to about 60 m/s, and the slow off-behind capture test drifted past its 10° limit. This is one line to revert.
3. **The normal AoA cap is 28°, not about 30°.** At 30°, the 3,000 m / 150 m/s off-behind capture drifts 10.5°, against the existing test's 10° limit. At 28° it drifts 8.9°.
4. **The 60° settle target is 3.7 s, not 2.5 s.** At 250 m/s, 12 G gives about 26°/s of turn, so 60° plus the roll-in can't finish in 2.5 s while normal flight stays under the 15 G damage onset. Instructor-gain sweeps (roll, pitch and yaw) gained at most about 0.2 s and made the 150 m/s cases worse, so the gains were left alone. The lever for snappier big turns is a higher normal G cap, closer to 15.
5. **The airbrake speed targets were restated from measurement.** In a 10 s braked hard turn from 250 m/s, the brake (its drag plus the raised caps) takes the jet down to about 83 m/s. Measured minimums:
   - full brake: 83 m/s;
   - raised caps without the drag: 106 m/s;
   - drag with normal caps: 97 m/s;
   - no brake: 218 m/s.

   Straight-line braking at full burner can't reach 150 m/s in 4 s with any reasonable drag. The tests now pin:
   - straight braking ends below 185 m/s after 4 s;
   - a braking hard turn reaches 150 m/s within 3.5 s;
   - minimum speed stays above the spec's 75 m/s near-stall line, with AoA inside the cap, over 10 s.
6. **Negative over-G damage can no longer be reached.** The negative cap is −4 G with or without the brake, and the damage onset is −5 G. Only the old override could get there.
7. **The 20 G airbrake cap is not reached below about 400 m/s.** The braked pull runs out of lift at the 35° AoA cap first. Damage starts at about 260 m/s and up.
8. **The fly-by-wire AoA limiter now looks 0.3 s ahead.** It uses AoA plus AoA rate × 0.3 s. Without this, a braked pull at idle throttle overshot the 35° cap by 1.4 to 1.5°, because the jet slows quickly while the limiter catches up. Raising or lowering the limiter gain instead made other cases worse. The 0.3 s lookahead is the smallest that holds every case within 1°. Turn and settle times were unchanged.

## Tests

- Removed, because the override is gone by owner decision: the override direct-deflection, override-ignores-AoA and `override_can_stall` tests.
- Moved to the new limits:
  - the FBW G, AoA and negative-G limiter tests (12.5 G, 32°, −4.5 G);
  - the stick-mapping test;
  - `fbw_caps_g`, which now also asserts the peak stays below the damage onset;
  - the F-16 limits test, the version test, and the lift-perpendicular test (× `liftScale`).
- Added:
  - the airbrake limit selection, the airbrake keeping a pull at 14 G, and the airbrake AoA limiter at 37°;
  - a non-boolean airbrake counting as off;
  - airbrake damage pulls;
  - `airbrake_exceeds_damage_onset` and `airbrake_release_returns_to_normal_cap`;
  - the airbrake force's direction and magnitude, and zero force at zero airspeed;
  - the airbrake slowing the jet, and the airbrake with boost (deterministic, with both forces applying);
  - instructor pass-through and rescaling to the airbrake cap;
  - `Handling.spec.luau`: the 60° settle, the 180° turn times, nudge overshoot, straight braking, a braking turn, and a braked low-speed pull.
- After the review, these were added:
  - a release test from at least 17.5 G, with a bobble check;
  - idle-throttle braked pull and turn AoA tests;
  - the airbrake still pulling at 32°;
  - the 75 m/s floor in place of 65.
- Suite: 272 passed, 0 failed.

## Playtest

See checklist sections 1.3, 1.4 and 1.5. Nothing here has been flown in Studio.
