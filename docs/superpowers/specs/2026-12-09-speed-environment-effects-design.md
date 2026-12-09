# Speed Environment Effects: Blur, Dust, Shake, Colour — Design

Date: 2026-12-09
Status: Approved by owner (2026-12-09)
Builds on: [Speed Feel: FOV Kick](2026-12-09-speed-feel-camera-design.md). Adds to the spec's §8.8 chase camera ("conveys speed and G"). Purely visual: nothing here touches the flight model, the inputs or anything the server validates.

## Intent and why

Get as close as Roblox allows to Ace Combat's sense of speed near the ground: the world blurs while the jet stays sharp, dust whips past the canopy, the camera buzzes and the picture gets punchier as speed builds.

Roblox has no per-pixel motion blur (no custom shaders, no velocity buffer, no access to the rendered frame), so the blur is a stand-in: distance blur that leaves the jet's distance band sharp.

## Owner decisions (2026-12-09)

- **Option 1: speed-scaled depth-of-field blur** on the environment, with the jet kept sharp. Directional streak textures on the rock (option 2) are not built now; they may follow if this feels like soft focus rather than motion.
- **Also build:** ground-level dust and debris, slight camera shake when fast and low, and a colour/contrast boost with speed.
- **Screen-space speed streaks stay removed** (owner decision earlier the same day).
- **After the first playtest (2026-12-09):**
  - **Camera shake removed.**
  - **Depth-of-field blur removed.** It blurred everything, not just the passing terrain. The blur approach is to be rethought.
  - **Dust restyled as soft, glowing cloud puffs** instead of small motes and grit, because the motes looked unrealistic. The puffs start at about 4 m and billow to about 11 m. They are mostly transparent (0.72 at their most solid), lightly self-lit (`LightEmission` 0.35), slowly spinning, and drift upward. Fewer of them: 140 per second at 340 m/s, 1.6 s life, at most 260 alive. The spawn box is 140 × 320 × 10 m.
  - **Ground dust removed entirely** after the second playtest. The cloud puffs didn't work either.
  - The colour boost stays. It is now the only effect from this spec still in the game.
  - Sections 1 and 3 below are kept for the record only.

## Shared drive values

All four effects are driven by two factors, each 0 to 1, computed in the pure shared module `SpeedFeel` and eased on the client over about 0.2 s, so a single sensor reading can't make anything flicker:

- **speed factor:** 0 at 150 m/s or slower, rising linearly to 1 at 340 m/s (about Mach 1 at sea level);
- **terrain factor:** from the existing proximity sensor (nearest rock in any direction, 100 m range): 0 at 100 m or further, 1 at 10 m or closer.

**Low-and-fast intensity = speed factor × terrain factor.** Effects that should exist only near the ground use this. Effects that should also exist in open sky use a share of the speed factor alone, as listed below.

Everything is zero while crashed and resets on respawn.

## Behaviour and targets (builder tunes inside these)

### 1. Environment blur (`DepthOfFieldEffect`)

- **Focus on the jet.** The chase camera sits about 36 studs from the jet's centre and the jet is 15 m long (1 stud = 1 m), so `FocusDistance` is about 36 and `InFocusRadius` about 10. The band from about 26 to 46 studs stays sharp; the jet never blurs.
- **Near blur is off** (`NearIntensity = 0`): nothing should be between the camera and the jet.
- **Far blur** (`FarIntensity`) = 0.5 × (0.25 × speed factor + 0.75 × low-and-fast intensity). So, roughly:
  - cruising in open sky: none;
  - Mach 1 in open sky: about 0.13 (a hint);
  - Mach 1 with rock within 10 m: 0.5.
- The cap of 0.5 is deliberate: the blur also softens what is ahead, including the next gate. The playtest decides whether it goes up or down.
- **Known Roblox limit:** depth-of-field is likely disabled at low graphics quality settings. Those players simply don't see the blur. To be confirmed in the playtest.

### 2. Ground dust and debris (`ParticleEmitter`)

- Small sand-coloured motes and a few darker grit specks, **left fixed in the world** where they spawn (zero speed, no drag), so the jet's own speed makes them whip past.
- **They spawn ahead of the jet, just above the ground below it.** Once per proximity sample (30 Hz), a straight-down raycast up to 150 m finds the ground. An invisible anchored emitter part is moved to that point, pushed forward along the jet's ground track by half its length. The emitter part is a flat box 120 m wide and 300 m long (along the jet's heading), and particles spawn up to 8 m above the ground. Moving the box only changes where new particles appear; particles already spawned stay where they are.
- **Active only when the ground is within 150 m below the jet and the speed factor is above zero.**
- **Rate scales with ground speed**, so the dust density in the world stays about the same at any speed: about 600 particles per second at 340 m/s, scaled linearly by airspeed.
  - Also scaled by how close the ground is: full rate at 20 m above the ground or lower, fading to 0 at 150 m.
- **Particle life is about 1.2 s.** Each particle fades in over its first 15% so motes don't pop into view, and fades out over its last 30%.
- **Size:** about 0.3–0.8 m for motes and 0.15–0.3 m for grit. These are tuning numbers.
- **Performance cap:** at most about 800 live particles. The emitter rate is clamped so it stays under that.

### 3. Camera shake

- A small **rotational** shake of the camera only, built from Roblox's smooth `math.noise` on three axes. It is not random jumps.
- **Amplitude:** up to 0.6° pitch and yaw and 0.4° roll, × low-and-fast intensity. It's none in open sky, whatever the speed.
- **Frequency:** about 9 Hz, so it reads as buffeting, not wobble.
- **It is layered on after the camera's follow smoothing.** It never feeds back into the camera's follow state or the aim. The mouse aim doesn't read the camera, so steering is unaffected. The aim reticle stays fixed on its world point, so it moves on screen with the shake, as it should.

### 4. Colour and contrast boost (`ColorCorrectionEffect`)

- **Contrast** +0.12 and **saturation** +0.15 at full speed factor, scaled linearly. This applies in open sky too.
- A further +0.05 contrast × low-and-fast intensity.
- No tint and no brightness change. The look of the map stays the same at cruise.

### Relation to the FOV kick

Unchanged. The FOV kick reacts to acceleration. These effects react to speed and closeness. They stack.

## How it's built

- **`src/shared/Camera/SpeedFeel.luau`** (pure) gains:
  - `speedFactor`, `terrainFactor`, `lowAndFastIntensity`;
  - `blurFarIntensity`, `shakeAmplitudeDegrees`, `colorBoost` (contrast and saturation), and `dustRateScale` (ground distance and airspeed);
  - every number above in its config table.
- **New `src/client/Camera/SpeedEffects.luau`:**
  - owns the `DepthOfFieldEffect` and `ColorCorrectionEffect`, both parented to the camera so they only affect this player;
  - owns the eased drive values;
  - computes the shake offset.
- **`ChaseCamera`:** applies the shake rotation after the follow, as an extra `CFrame` rotation.
- **New `src/client/Jet/GroundDust.luau`:**
  - owns the emitter part (anchored, `CanCollide`, `CanQuery` and `CanTouch` all false, transparent), placed in a folder that the collision, proximity and radar raycasts all ignore. The jet's own crash sweep must never hit dust;
  - owns the ground raycast;
  - sets the emission rate.
- **`JetController`:** passes airspeed, the proximity reading and the crashed state to these each frame.
- `math.noise` is used only in client cosmetic code, not in the flight model.

## Builder's calls made while building

- **The ground raycast runs every frame, not at 30 Hz.** It's one ray, so it's cheap, and the emitter then follows the jet smoothly.
- **The dust emitter part has `CanQuery = false`** instead of living in a folder that each raycast ignores. Roblox already leaves `CanQuery = false` parts out of raycasts and shape casts, so the crash sweep, proximity sensor and radar altimeter can't hit it without any change to their ignore lists.
- **Particle texture:** Roblox's built-in `rbxasset://textures/particles/smoke_main.dds`, so no upload is needed. Swap it if it looks wrong.

## Tests (per CLAUDE.md "what to test")

The fiddly maths, where a slip would silently break the effect:
- the speed and terrain factors are 0 and 1 at their end points, rise in the right direction, and stay within 0 to 1;
- low-and-fast intensity is 0 in open sky at any speed;
- the blur, shake and colour boost are zero at cruise, and never exceed their caps;
- the dust rate is zero above 150 m, rises with speed, and is clamped to the live-particle cap.

The look, the dust placement and the shake feel are checked in the playtest.

## Non-goals

- True per-pixel or directional motion blur. Directional streak textures on the rock (option 2) are kept for later.
- Dust kicked up off canyon walls. This version is floor only.
- Wingtip vapour trails, G blackout, sound.
- A settings toggle for any effect.

## Playtest checklist

1. Cruise at about 200 m/s in open sky: no blur, no shake, no dust, colours as before.
2. Mach 1 in open sky: a slight blur on distant terrain, punchier colour, no shake.
3. Fast and low over the canyon floor: dust whips past under and around the jet, the camera buzzes lightly, and the walls blur. **The jet itself stays sharp.**
4. Fly a canyon wall within about 10 m at speed: the blur is strongest. Can you still read the next gate and the terrain ahead? If not, the blur cap needs lowering.
5. Climb away: dust stops, shake fades, and blur and colour ease back over about 0.2 s. Nothing snaps.
6. The reticle moves with the shake, but steering is not affected.
7. Crash and respawn: no effect stays stuck on.
8. Frame rate unchanged in the canyon at full dust (Shift+F5).
9. Optional: set Studio's graphics quality low and confirm the blur disappears without errors.
