# Golden-hour sun ahead of the spawn: design

Owner request, 2026-12-09. Small change.

## Intent

When the jet spawns, the pilot flies straight at a low sun at the far end of the first straight, with god rays coming off it through the canyon. It's about the look of the opening run.

## What it touches

Only the `Lighting` node in `default.project.json` (added on branch `feat/canyon-sky-lighting`). No code.

- The jet spawns facing −Z (`AirStartLookVector = (0, 0, -1)`), 200 m into a 2,000 m straight run-in.
- Roblox places the sun from `TimeOfDay` and `GeographicLatitude`. At noon the sun is on the north–south line (−Z is north). Its height is `90° − |latitude − 23.5°|`, on the north side when the latitude is below 23.5°. Source: Nevermore `SunPositionUtils`, a community copy of the engine's maths. It has not been checked against `Lighting:GetSunDirection()` yet; the playtest does that.

## Approaches

| | Sun height | Trade-off | |
|---|---|---|---|
| Golden hour | about 12° | Strongest rays, sun just above the canyon end; walls and jet facing you are backlit | **Owner picked** |
| Medium | about 25° | Brighter scene, softer rays, sun near the top of the screen | Not chosen |

A scripted sun (moving `ClockTime` at runtime) is out: the spawn is fixed, so fixed properties are enough.

## Design

- `TimeOfDay` 14:00 → **12:00**, so the sun sits exactly on the canyon line.
- `GeographicLatitude` 41.7333 → **−54.5**, which gives a 12° sun to the north: expected `GetSunDirection() ≈ (0, 0.208, −0.978)`.
- `Sky.CelestialBodiesShown` false → **true**, so the sun disc is drawn.
- `SunRays` stays as the owner set it (Intensity 0.204, Spread 1). Tune after flying it.

## Constraints

- The camera shows about 35° above the nose (70° vertical field of view), so 12° is on screen in level flight.
- The walls rise about 210 m above the spawn height. At the first bend, 1.8 km ahead, they block the sun only below about 7°. So 12° clears them.

## Non-goals

No day/night cycle, no moving sun, no change to the map, no other lighting changes.

## Left to the builder

None. Verification: `rojo build`, check the built place's properties, and run the standard checks.

## Playtest

1. In Studio, command bar: `print(game.Lighting:GetSunDirection())`. Expect about `0, 0.21, -0.98`. If not, the community formula is wrong, so stop and re-derive.
2. Spawn: the sun is dead ahead, low over the far end of the straight, with rays.
3. Say whether the backlit walls are too dark, and whether the rays are too strong or too weak.

## Owner change, 2026-12-09: sunset, less glare

The sun was the right place but too big, too bright and had too many rays when looked at directly. The owner asked for a sunset that looks as realistic as possible, keeping the rays over the canyon.

- Sun height 12° → **7°** (`GeographicLatitude` −59.5): it grazes the far rim of the first straight at the spawn (the rim is about 6.6° up from there) and slides behind the rock as you fly toward it. Lower would hide it at the spawn.
- `SunAngularSize` 21 → **10**.
- Glare when looking into the sun: `SunRays` Intensity 0.204 → **0.1**, Spread 1 → **0.7**. `Bloom` Intensity 1 → **0.4**, Threshold 0.8 → **1.5**, Size 2 → **24** (only the sun blooms, and softly). `ColorCorrection` Brightness 0.1 → **0**, Contrast 0.2 → **0.1**, tint slightly warmer (255, 240, 222).
- Sunset light: `GlobalShadows` **on** (long wall shadows across the floor), `ColorShift_Top` **(255, 170, 110)** for orange light on sunlit faces, `OutdoorAmbient` (128, 128, 128) → **(120, 100, 90)** and `Ambient` → **(70, 62, 60)** so the shade is darker and warm. `Atmosphere` Haze 0 → **1.5** for a warm band at the horizon, Glare 0 → **0.3** for a soft halo around the sun instead of hard rays. Density and offset stay at the owner's 0.22 and 0.25.
- All builder's calls, not flown. Shadows cost frame rate in a 20k-part canyon: check Shift+F5.

## Owner change, 2026-12-09: afternoon sun height

The owner asked for the sun higher in the sky, at an afternoon height.

- Sun height 7° → **30°** (`GeographicLatitude` −36.5). Still dead ahead of the spawn on the canyon line (`TimeOfDay` stays 12:00). Expected `GetSunDirection() ≈ (0, 0.5, −0.866)`.
- 30° is a builder's call: well clear of the canyon rims, and still inside the roughly 35° the camera shows above the nose in level flight.
- The sunset colour settings above (orange `ColorShift_Top`, warm ambient, haze) are unchanged.
