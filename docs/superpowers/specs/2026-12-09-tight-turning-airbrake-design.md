# Tighter Turning and Airbrake — Design

Date: 2026-12-09
Status: Approved by owner (2026-12-09)
Changes: the spec's §8.2 fly-by-wire limits and the limiter override (owner decision, 2026-12-09). Space becomes an airbrake.

## Intent and why

Turning should feel much tighter and more responsive and be easier to control, while staying believable. The jet is still flown by its forces and moments, with no scripted turn assist. Space stops being the over-G unlocker and becomes an airbrake: hold it to slow down hard and turn much tighter. Over-G airframe damage stays part of the game, so the fly-low-to-survive loop keeps working.

## Owner decisions

- **Option A: damage stays reachable.** While the airbrake is held, the fly-by-wire G and AoA caps are raised above the 15 G damage onset. A hard braking pull at speed can still overstress the jet. You take damage high up and are protected near terrain, as now.
- **Approach 2: game-tuned aerodynamics.** The F-16's lift and pitch authority are scaled up so the jet turns like a lighter, more agile fighter. The fly-by-wire limits and the instructor are retuned to use that extra authority.
- **The limiter override is removed.** Space no longer gives direct stick-to-surface control. The jet stays under fly-by-wire control at all times, so it can't casually stall or depart.

## Measured starting point (headless sim, instructor flying, 1,000 m, full throttle)

| | Now |
|---|---|
| 180° turn at 150 / 250 m/s | 9.2 s / 9.4 s |
| Peak G in that turn at 150 m/s | 6.0 (lift-limited) |
| Nose onto a reticle 60° to the side, 250 m/s | 4.3 s |

## Behaviour and targets (builder tunes inside these)

- **Normal limits:** about +12 / −4 G, 30° AoA, roll rate about 5.5 rad/s, control surfaces about 120°/s (were 9 G, −3 G, 25°, 4 rad/s, 60°/s). Normal flight stays below the 15 G damage onset.
- **Lift:** a `liftScale` of about 1.4 on the whole lift table, plus more pitch control power so the fly-by-wire can reach its AoA cap at low speed.
- **Responsiveness targets at 250 m/s:** nose within 2° of a reticle 60° to the side in about 2.5 s or less (was 4.3 s). A 180° turn is clearly faster than today at 150 and 250 m/s. Small nudges settle with no more than about 2° of overshoot and no wing rock.
- **Airbrake (Space held):**
  - Extra drag from a new config value, `airbrakeDragCoefficient`, applied against the airflow, scaled by dynamic pressure, the same way the existing drag is.
  - Strength target: at full throttle, braking in a hard turn takes the jet from 250 m/s to about 150 m/s in roughly 3 to 4 s. Holding it should not drag the jet down to near stall (about 75 m/s) in a normal turn.
  - While held, the caps rise to about +20 G and 35° AoA (35°, not the 40° floated in conversation: the F-16 lift table peaks at 35°, and a cap past the peak would let the brake stall the jet). The instructor and keyboard stick map onto whichever caps are active.
  - Throttle is independent. The airbrake doesn't cut it, so you can brake with the burner lit and recover speed by letting go.
- **Damage:** onset (+15 / −5 G), rates and proximity rules are unchanged.
- **HUD:** the OVERRIDE label becomes AIRBRAKE. The keyboard, boost and manual-axis labels are unchanged.

## How it's built

- `StickInputs.limiterOverride` is replaced by `airbrake: boolean`. It is sanitised the same way, and the field stays in the shared sim, so it stays deterministic and the server can re-check it.
- `FlyByWireLimits` gains the airbrake caps (or a second limits table) in `F16.fbw`. The FBW and the instructor pick the active set from `inputs.airbrake`.
- The airbrake drag is added in the shared flight model, not the client.
- `flightModelVersion` goes from 1 to 2, because the physics changed.

## Tests

- Envelope and FBW tests that pin the old numbers (9.5 G peak, 26° AoA, the override pull) are updated to the new limits. This is the owner change, not a test being weakened.
- New tests:
  - the airbrake adds drag and only while held;
  - with the airbrake held, a full pull at speed passes 15 G and stays within the raised cap;
  - without the airbrake, a full pull stays under 15 G;
  - the airbrake input is sanitised and deterministic.
- The instructor tests stay. Gains are retuned to pass them.

## Approaches considered

1. Raise the limits and retune the instructor on stock F-16 aerodynamics. Rejected: no gain at low and medium speed, because the turn is lift-limited there.
2. **Chosen:** option 1 plus game-tuned lift and pitch authority.
3. A scripted turn assist. Rejected: it breaks the project rule against faking physics.

## Non-goals

- Animated airbrake panels on the jet model.
- Gamepad or mobile bindings.
- Changing the damage numbers or proximity rules.

## Left to the builder

The exact values of the numbers above, within the targets, and the instructor gains. Report the final measured numbers.
