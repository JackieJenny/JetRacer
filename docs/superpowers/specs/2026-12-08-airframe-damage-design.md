# Airframe Damage and Ground-Proximity Protection — Design

Date: 2026-12-08
Status: Approved by owner (2026-12-08)
Replaces: the pilot G model in the M1 spec, §8.2 (greyout, blackout/G-LOC, redout and the G screen effects).

## Intent and why

Over-G costs the jet, not the pilot. Pulling extreme G damages the airframe, and flying close to terrain both repairs it and protects it. That makes the game's core idea, low and aggressive flying, the way to survive hard manoeuvres. It is a risk-and-reward loop: overstress the jet up high and you pay for it; do the same next to a canyon wall and you get away with it.

## Behaviour (owner decisions)

- **Pilot effects removed.** No greyout, blackout, tunnel vision or redout, and no forced loss of control.
- **Damage starts above 15 G** (owner change, 2026-12-08; was 10 G). Normal flying is capped near 9 G by the fly-by-wire, so damage only comes from holding Shift and pulling very hard.
- **Damage has no effect on handling.** At **100%** the jet explodes: the run ends and you respawn, the same as a crash.
- **Proximity heals.** Flying close to any surface repairs the jet: ground, mountainsides, canyon walls, buildings and other parts.
- **Proximity protects.** Pulling high G while close to a surface does no damage.
- **Low-altitude warning.** A warning pops up on the HUD when you are low or close to terrain.

## Numbers (builder's proposals, tune after playtest)

- **Damage rate:** 10% per second for each G above 15 (17 G costs 20%/s).
- **Negative G:** damage below −5 G at the same rate per G. Again, only reachable with Shift.
- **Proximity factor P:** 1 at 10 m or closer to the nearest surface, falling linearly to 0 at 50 m.
- **Healing rate:** 15% per second × P.
- **Protection:** damage rate × (1 − P). At 10 m or closer you're fully protected; between 10 and 50 m, damage is partly reduced.
- **Healing over G:** healing continues even while pulling over 15 G near a surface.

## How it's built

- **Shared simulation.** Damage is a field in the shared simulation state, so it stays deterministic and the server can re-check runs (spec §8.11). A new pure module, `AirframeDamage`, replaces `PilotG`. Each step it takes the load factor and the proximity distance.
- **Proximity measurement.** The client measures the distance to the nearest surface at 30 Hz with 10 short rays (down, forward, the four sides, up, and the four diagonals below), out to 50 m. Rays from the jet itself are excluded. The measured distance goes into the sim as a step input, alongside the stick inputs.
- **Clamping and logging.** Simulator input sanitising clamps the proximity distance to [0, 50] m and treats a non-finite value as "nothing nearby". When the server re-check is built (M2), it repeats the same rays on its own copy of the map, so a cheating client can't simply claim to be near the ground.
- **Explosion.** At 100% the jet takes the same path as a collision crash: explode, freeze for 2 s, then respawn.
- **HUD.** An airframe health bar (green, then orange below 50%, then red below 25%), a "REPAIRING" tag while healing, and a "PROTECTED" tag while over 15 G and protected.
- **Proximity warning (builder's proposal).** A "LOW ALTITUDE" or "TERRAIN" warning shows whenever the nearest surface is within the 50 m proximity range. "LOW ALTITUDE" is used when the closest ray is the downward one, and "TERRAIN" when it's a side, forward or upward ray. It flashes at a fixed 3 Hz (owner change: no speed-up as you get closer) in amber, and is solid red within 10 m. It is visual only, with no sound in this change. It is driven by the same 30 Hz proximity rays, so it adds no extra cost.
- **Removals.** `PilotG`, `GEffects`, the unconscious-pilot path in the simulator and the pilot fields in `FlightState` all go. Tests for them are removed with the code. Every other test bound stays unchanged.

## Approaches considered

| Approach | Trade-off | Chosen? |
|---|---|---|
| **Damage in the shared sim, with proximity as a measured input** | Deterministic and server-checkable; needs a proximity input | ✅ |
| Damage tracked on the client only | Simpler, but the server can never verify it, which breaks the trustworthy-times anti-goal | ✗ |
| Server-side proximity only | Too slow and laggy to drive a per-frame effect you feel | ✗ |

## Non-goals

Damage effects on handling, visible damage on the model, smoke trails, sound, and partial repairs at pickups.

## Left to the builder

The exact ray directions and count, HUD styling, and the explosion visual (a placeholder is fine).
