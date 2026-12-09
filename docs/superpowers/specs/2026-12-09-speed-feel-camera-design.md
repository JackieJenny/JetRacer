# Speed Feel: FOV Kick — Design

Date: 2026-12-09
Status: Approved by owner (2026-12-09). Speed streaks built, then removed by owner decision (2026-12-09).
Changes: adds to the spec's §8.8 chase camera ("conveys speed and G"). Purely visual: nothing here touches the flight model, the inputs or anything the server validates.

## Intent and why

Speed should be felt, especially when flying low past the canyon walls. Two effects:

1. **Field of view reacts to speed and to changes in speed.** It widens as the jet gets faster, kicks wider while accelerating (afterburner), and pulls in while slowing (airbrake), then eases back.
2. **Speed streaks** stand in for motion blur, which Roblox doesn't have. Thin lines rush outward at the screen edges, stronger at high speed and when close to terrain. The centre of the screen stays sharp.

## Owner decisions (2026-12-09)

- **Stronger FOV (2026-12-09, later the same day):** the owner asked for a bigger change on acceleration and at high speed. Speed part now 70° to **90°** at Mach 1, kick **0.7° per m/s²**, capped at **+10° / −8°**, overall range 62° to 100°. The numbers below are the original ones, kept for the record.
- **Speed streaks removed after the first build.** The owner didn't like them. There is no motion-blur stand-in; the FOV kick alone conveys speed. The streak design below is kept for the record only.

- **Speed streaks**, not edge blur or full-screen blur. Roblox has no true motion blur; `BlurEffect` would blur the terrain ahead and hurt low flying.
- **FOV = speed-based value plus an acceleration kick.** Not speed only, not acceleration only.

## Behaviour and targets (builder tunes inside these)

### FOV

- **Speed part (unchanged):** 70° at rest, rising linearly to 80° at Mach 1, held at 80° above.
- **Acceleration kick:** the jet's along-track acceleration (change in airspeed per second) adds about **0.4° per m/s²**, capped at **+6°** when speeding up and **−5°** when slowing down.
  - Reference points: afterburner from 200 m/s is roughly +10 m/s², so about +4°. A hard airbrake (250 to 150 m/s in 3 to 4 s) is roughly −25 to −33 m/s², so it hits the −5° cap.
- **Smoothing:** the kick eases toward its target with critical damping (no overshoot), settling in about 0.5 s, so the FOV never jumps and eases back to the speed value once speed is steady.
- **Range:** 65° to 86° overall.
- **Respawn and crash:** the kick resets to zero on respawn. While the jet is frozen after a crash, acceleration reads zero, so the FOV eases back to the speed value.

### Speed streaks

- About 28 thin, light, semi-transparent lines. Each rushes outward from the centre and stays in the **outer ring of the screen** (further than 40% of the way from the centre to a corner), so the area you aim through stays clear.
- **Strength** (0 to 1) drives how opaque and how long the streaks are, and how fast they move:
  - **speed factor:** 0 below 150 m/s, rising to 1 at 340 m/s (about Mach 1 at sea level), so cruising stays clean;
  - **terrain factor:** from the existing proximity sensor (100 m range, already used for damage protection): 0 at 100 m or further, 1 at 10 m or closer;
  - **strength = speed factor × (0.35 + 0.65 × terrain factor)**. Fast in open sky gives light streaks; fast and low in the canyon gives strong streaks.
- Strength eases in and out over about 0.2 s, so a single proximity reading can't make it flicker.
- Streaks sit under the HUD, so they never cover the readouts.
- No streaks while crashed.

## How it's built

- A pure shared module `src/shared/Camera/SpeedFeel.luau` (no Instances or services, same as the other shared maths):
  - `fieldOfViewDegrees(mach, smoothedKickDegrees)`;
  - `kickTargetDegrees(accelerationMetersPerSecondSquared)`;
  - `streakStrength(airspeedMetersPerSecond, proximityDistanceMeters)`;
  - a config table with all the numbers above.
- **Acceleration** is measured in `JetController` from consecutive simulation steps: (airspeed − airspeed one step earlier) / `Simulator.TIMESTEP`. The physics already runs at 240 Hz, so this is smooth and doesn't depend on the frame rate.
- `ChaseCamera.update` gets the acceleration and smooths the kick with the existing `CriticalDamping` helper.
- A new client module `src/client/UI/SpeedStreaks.luau` holds its own `ScreenGui` with a lower `DisplayOrder` than the HUD. It is driven each frame from `JetController`. It uses Roblox's `Random` for the streak positions, which is fine because this is client-only cosmetic code, not the flight model.

## Tests (per CLAUDE.md "what to test")

Only for the maths where a sign slip would silently invert the feel:
- accelerating widens the FOV, slowing narrows it, and both caps hold;
- streak strength is 0 below 150 m/s, rises with speed and with closeness to terrain, and stays within 0 to 1.

Visual layout and animation are checked in the playtest.

## Non-goals

- True per-pixel motion blur (not possible in Roblox without engine support).
- Streaks pointing toward the nearest wall. The proximity sensor gives a distance, not a direction. This could come later.
- Camera shake, G-induced vignette or blackout, sound.
- Any settings menu to turn effects off.

## Playtest checklist

1. Cruise at about 200 m/s in open sky: little or no streaking, FOV steady.
2. Light the afterburner: the FOV visibly widens a few degrees, then settles as speed steadies.
3. Hold the airbrake at speed: the FOV pulls in, then eases back after release. Nothing jumps or bounces.
4. Fly fast and low along a canyon wall: streaks get clearly stronger as you get closer. The centre stays readable.
5. The HUD is never covered by streaks.
6. Crash and respawn: no stuck FOV kick, no streaks while crashed.
7. The frame rate is unchanged (Shift+F5).
