# Pedal Throttle — Design

Date: 2026-12-11
Status: Approved by owner (2026-12-11)
Changes: the M1.7 throttle and boost controls (scroll-wheel throttle, Left Shift boost) and the airbrake key's effect on throttle in `2026-12-09-tight-turning-airbrake-design.md` (owner decision, 2026-12-11).

## Intent and why

The throttle should work like a gas pedal, the way Ace Combat's does, instead of a lever you set and leave. Hold a key to speed up, hold the brake to slow down, and with neither held the jet goes back to a cruise setting. Speed still comes from real thrust and drag, not from a scripted speed hold.

## Owner decisions (2026-12-11)

- **Left Shift is the accelerator.** Holding it sets full throttle, which is full afterburner.
- **Boost is removed completely:** the extra boost thrust, the 0.15/s boost airframe damage and the BOOST HUD label.
- **Space cuts the throttle to idle** and also deploys the airbrake (drag plus the raised G and AoA caps, as now).
- **Airbrake kept as is after the retune check (2026-12-11).** `airbrakeDragCoefficient` stays 0.4 and the airbrake caps are unchanged. Holding Space through a long hard turn costs a stall: that's the player's risk to manage, and Shift + Space is the safe hard turn.

## Approaches considered

For what to do with boost:
1. A separate accelerate key, with Shift boost on top (three speed levels, keeps the risk-for-speed gamble).
2. **Shift becomes the accelerator and boost goes (picked).** The simplest option and the closest to Ace Combat.
3. Shift accelerates, and a double-tap-and-hold boosts. Rejected as fiddly.

For the brake:
- **Idle plus airbrake (picked).** Matches the pedal feel.
- Airbrake only, over cruise thrust. This would have kept the current tuning, but braking would feel weaker.

## Behaviour

| Keys held | Throttle setting | Airbrake |
|---|---|---|
| Neither | Cruise: 0.9, full military thrust, burner unlit | Off |
| Shift | 1.0, full afterburner | Off |
| Space | 0.0, idle | On |
| Shift + Space | 1.0, full afterburner | On |

- The throttle setting jumps straight to the value in the table. The engine's existing spool lag (`spoolTimeConstantSec`) is what smooths the change in thrust. Nothing clamps or holds speed.
- *Builder's call:* cruise is 0.9 (full military power, the same as today's starting setting) rather than the 85% I first suggested. On this engine's curve 0.85 is only about 94% of military thrust, and 0.9 is the clean "everything short of burner" point.
- *Builder's call:* with both keys held, Shift wins the throttle and the airbrake stays out. That's a powered brake-turn, which you can fly today.
- The scroll wheel no longer does anything.
- The HUD throttle bar stays and shows the setting. The afterburner indicator lights while Shift is held, as it already does above 0.9.
- Respawn starts at cruise.

## Shape of the change

- **Client input** (`InputReader`): drop the scroll throttle and the boost key, and compute the throttle setting from Shift and Space using the table above. I'd put the table in a small pure shared function so it can be tested.
- **`StickInputs`**: `boost` is removed. `throttle` and `airbrake` stay, so the flight model, the instructor and server validation see the same inputs as before.
- **Flight model**: remove `Engine.boostThrust`, the boost branch in `Simulator`, and the boost damage in `AirframeDamage`. Remove `boostThrustMultiplier` and `boostDamagePerSecond` from `F16` and `Types`.
- **HUD**: remove the BOOST label and the `boost` field from `HudControls`.
- **Tests**: the boost tests in `AirframeDamage.spec` (and any boost cases in `Engine`, `Simulator`, `F16` and `HudFormat`) are removed with the code they cover. This is allowed because the owner decided to remove boost. Added: a test of the key-to-throttle table, including both keys held.

## Airbrake retune check

The airbrake was tuned at full throttle: 250 to 150 m/s in about 3 to 4 s in a hard turn, without dragging the jet to near stall (about 75 m/s) in a normal turn. At idle it brakes harder. Before changing anything:

1. Measure in the headless sim, braking at idle in a hard turn and in a normal turn from 250 m/s at 1,000 m.
2. Report the numbers to the owner.
3. Only if long brake-turns approach stall, propose a lower `airbrakeDragCoefficient`. The owner decides. It isn't changed silently.

### Measured result (headless, 250 m/s at 1,000 m, key held 10 s)

| Case | To 150 m/s | Lowest speed |
|---|---|---|
| Hard turn, Space (idle + airbrake) | 2.3 s | 55 m/s (below 75 after about 5 s) |
| Hard turn, Shift + Space | 2.6 s | 86 m/s |
| Straight, Space | 4.2 s | 94 m/s |

Lowering the drag doesn't stop the dip: even at zero drag the minimum is 69 m/s. Neither does a throttle floor: at 0.9 it's 73 m/s. The energy loss comes from the tighter turn the raised airbrake caps allow. The owner kept it as is.

## Non-goals

- Analogue or gamepad trigger throttle.
- A speed-hold autopilot.
- Any new HUD design beyond removing BOOST.

## Playtest checklist

1. Spawn with no keys held: the jet settles at cruise speed, and the throttle bar sits just under the afterburner mark.
2. Hold Shift: the afterburner lights, the FOV kicks wider and speed builds. Let go: thrust eases back over the spool time, with no jolt.
3. Hold Space at speed: the jet slows hard, AIRBRAKE shows and the bar drops to empty. Let go: it recovers back toward cruise.
4. Do a long brake-turn with Space held: does it bleed toward stall too quickly? This is the main tuning question.
5. Hold Shift and Space together in a turn: you get a tight, powered turn.
6. Scrolling does nothing. Shift no longer damages the airframe.
