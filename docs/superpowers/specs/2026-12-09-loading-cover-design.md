# Loading screen and reset cover: design

Owner request, 2026-12-09. Small change.

## Intent

The player should never see canyon walls being drawn in. Today that shows in two places: on first join, where the jet is already flying while the renderer builds the walls around it, and after pressing R far down the course, where the camera jumps back to the start and the start area is rebuilt in front of the player.

## What we know

- The map is not downloaded live. `StreamingEnabled` is off, so all 20,365 parts arrive before the jet script runs.
- The drawing in comes from Roblox's renderer. It builds the area around the camera and drops far areas. The owner confirmed it depends on distance: at maximum graphics quality the walls stop drawing in while flying. A reset near the start doesn't redraw; one far down the course does.
- A crash and R both call the same `respawn()`, which moves the jet and camera back to the air start. The map is never touched.
- Roblox has no API to force the whole map drawn, or to report that an area has finished drawing.

## Approaches

| | | |
|---|---|---|
| A. Cover plus warm-up at the start | Loading screen on join; the camera parks at the spawn behind it while the area draws; a short cover on every reset | **Owner picked** |
| B. A plus a warm-up run along the whole route | Longer load; doesn't help, because the renderer drops far areas again and max quality already stops pop-in while flying | Not chosen |

## Design

**On join**
1. A script in `ReplicatedFirst` runs before anything else. It removes Roblox's default loading screen and shows our cover straight away, fully opaque, so the map never flashes up.
2. The jet controller waits as it does now (game loaded, collision group, map). Then it preloads the sky and lighting assets with `ContentProvider:PreloadAsync`.
3. It puts the jet at the air start and parks the chase camera behind it. The flight simulation does not step while the cover is up: the jet is frozen at its start state.
4. It holds for a warm-up time so the renderer can draw the start area.
5. The cover fades out and the simulation starts. Mouse movement made during the cover is discarded, so the aim starts dead ahead.

**On reset (R or after the 2 s crash display)**
1. The cover fades in quickly.
2. `respawn()` runs, the camera parks at the start, and the jet is frozen. Then it holds for a shorter warm-up.
3. The cover fades out and the simulation resumes.

**The cover**: full screen, dark, with "Loading canyon…" on first join and no text on resets. It draws above the HUD.

## Builder's calls (tune in the playtest)

- Join warm-up **3 s**, reset warm-up **1 s**, fade in **0.25 s**, fade out **0.5 s**. These are fixed times because Roblox gives no "finished drawing" signal. If walls still draw in after the fade, raise the warm-up.
- One shared cover module, required by the `ReplicatedFirst` script and by the jet controller.
- No unit tests: this is UI and wiring, so the playtest checks it (CLAUDE.md "What to test").

## Non-goals

A progress bar, a warm-up run along the whole route, changes to the map or its part count, and anything server-side.

## Anti-goals

- The simulation stepping while the cover is up, so the jet flies off unseen and the fade reveals it already moving or crashed.
- A flash of the map between Roblox's loading screen and ours.
- Input during the cover carrying over into the run.

## Playtest

1. Join: you see a dark loading screen with "Loading canyon…", never the canyon being built. Then it fades in onto a fully drawn canyon with the jet at the start.
2. Fly far down the course and press R: a short dark fade, then a fully drawn start. No walls appear after the fade.
3. Crash far down the course: after the 2 s crash display, the same fade.
4. Move the mouse during the cover: the jet still starts aiming dead ahead.
5. If walls appear after the fade, say which one (join or reset) so its warm-up can be raised.
