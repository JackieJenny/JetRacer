# M1.9: the canyon is built from Parts on the client

> **Partly superseded by [M1.10](m1-10-baked-rock-canyon.md).** The map is no longer built on the client at load; it is baked into the place. `src/client/Maps/` and the TestArea map are gone, and the part budget is 30,000. The Parts-instead-of-Terrain decision and the corridor guarantee still stand.

Owner change, 2026-12-09. This replaces spec §8.9 "built with Roblox Terrain" for the canyon map.

## Why

The terrain canyon visibly popped while flying. Roblox draws distant terrain at lower detail and switches as you approach, and on tall carved walls at jet speed that switching is constant. Roblox has no setting to turn it off. The map also took several seconds to appear because the server carved it at startup and then sent the terrain changes to each client.

## What changed

| | Was | Now |
|---|---|---|
| Canyon walls, plateau, floor | Terrain: Sandstone plateau carved with Air, Sand floor | Anchored Parts: Sandstone walls, Sand floor |
| Grass ground | Terrain, 16 × 16 km | 64 anchored Grass Parts, 2,000 m tiles, top at y = 0 |
| Where the map is built | Server (`src/server/Maps/CanyonTerrain.luau`), then replicated | Each client builds it locally (`src/client/Maps/MapLoader.client.luau`) |
| Map geometry | Inside the terrain builder | Pure shared module `src/shared/Course/CanyonGeometry.luau`, unit tested |
| Route | `CanyonLayout`, seed 20261208 | Unchanged |
| Tier widths and heights, rim, plateau top | `CanyonConfig` | Unchanged values, now under `CanyonConfig.geometry` |

The TestArea map moved to the client with it (`src/client/Maps/TestArea.luau`) and is otherwise unchanged. It still uses a Terrain ground.

## How the geometry works

- The route is cut into spans: 200 m on straights and 24 m in bends. Each span gets one floor box and, on each side, one box per tier band (tier 1 to 2, tier 2 to 3, tier 3 to the rim). That gives 5,691 boxes plus 64 ground tiles.
- Each box is pitched to follow the floor slope, and buried 16 m below ground so its underside never shows.
- **Box length depends on the side of the bend.** On the outside of a bend a box is stretched to cover its outer edge. On the inside it stays short. A straight box face on the inside of a curve stands out into the canyon, by about 3 m on a 350 m hairpin if it were stretched.
- **Rims are cut back where passes run close.** A rim stops where the next pass's canyon begins (its tier-3 half-width plus half the 20 m sampling spacing). Without this, one pass's plateau would fill its neighbour's canyon. The current seed never brings passes that close, so a hand-built 700 m hairpin test covers this case.

## Rulings (builder's calls)

1. **(Superseded by M1.10: the map is now baked into the place.) The map is built on each client, not the server.** This is what makes loading fast: nothing is sent over the network, and generation plus geometry takes about 0.04 s. Collision and proximity already run on the client, so they see the same parts. The server currently uses no map geometry. When server-side re-simulation (§8.11) needs it, the server can generate the identical boxes from the same seed with `CanyonGeometry.boxes`, without any replication.
2. **The canyon edge stays within 0.5 m laterally and 1 m vertically of the intended shape**, checked every 10 m along the whole 31.8 km route. Terrain voxels were 4 m, so the Part canyon is closer to the design than the terrain one was.
3. **Part budget: 8,000.** The test fails above it, which protects load time.

## Verified

- `lune run tests/run`: 276 passed, 0 failed. That includes 4 new `CanyonGeometry` tests. Each catches a deliberately introduced bug: rim clipping off, lateral sign flipped, stretching applied on both sides of a bend, and the span overlap removed.
- `stylua --check src`, `selene src` (0 warnings) and `rojo build` all pass.
- **Not verified:** `luau-analyze` was not run on the new files. The client builder has never run in Studio.

## Playtest

1. Press Play. The canyon should appear within about a second, with no carving delay.
2. Fly the whole canyon. The walls should stay sharp, with no popping or reshaping as you approach them.
3. Fly low along the tier ledges and the floor. Proximity repair and the TERRAIN warning should work as before, and hitting a wall should crash you exactly where the wall is.
4. In tight bends, look at the inside walls. Small steps of at most 0.5 m between boxes are expected. Report anything larger.
5. While playing, Workspace → `Map` holds the parts. They are named `Ground`, `Wall` and `Floor`, so you can select one and see exactly what you hit.
6. Check the frame rate in the canyon (Shift+F5 in Studio). About 5,750 large anchored parts should be fine on a PC. Report it if it drops.
