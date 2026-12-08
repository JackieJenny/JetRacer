# M1 playtest checklist: flyable F-16

You fly it and judge the feel. Only the flight-model and airframe-damage numbers were verified offline, in Lune unit tests (plus stylua, selene, luau-analyze and `rojo build` passing). The client and server code (`src/client`, `src/server`) has not been type-checked against Roblox definitions and **has never run in Studio**. That includes the proximity rays, the HUD health bar and warning, and the crash explosion, so section 1.4 and the airframe items in section 2 are the first time that code runs. Expect some first-run rough edges, and report them (section 3).

Decisions made during the build, including where they differ from the spec or plan text, are recorded in [docs/decisions/m1-rulings.md](../decisions/m1-rulings.md).

Controls: mouse = aim (the jet flies toward the reticle). Holding any of W/S/A/D/Q/E flies the jet directly (manual) and frees the mouse to look around: W/S = pitch nose down/up, A/D = roll left/right, Q/E = yaw left/right. Left Shift/Left Ctrl = throttle up/down, Space = hold to override the G/AoA limiter, R = respawn.

Spawn: (0, 400, 6000) m, heading -Z, 250 m/s (900 km/h), throttle 0.9, level.

---

## 0. One-time setup on your computer

1. **Install Rokit**, then in the repo root run `rokit install`. This installs rojo 7.7.1, stylua, selene and lune from `rokit.toml`. Rokit may ask you to trust each tool on first install; answer yes.
2. Run `selene generate-roblox-std`. The generated `roblox.yml` is gitignored, so a fresh clone needs it before `selene src` will work.
3. **Install the Rojo plugin in Studio:** run `rojo plugin install`. It installs the plugin version that matches the CLI. Restart Studio if needed; a Rojo button then appears in the Plugins tab. Alternative: install Rojo from the Creator Store (Toolbox, Plugins) or the rojo.space install page, and keep its version at 7.7.x.
4. **Live sync:** run `rojo serve` in the repo root, open an empty Baseplate place in Studio, click Rojo in the Plugins tab and Connect. If you live-sync into a Baseplate place, **delete Studio's Baseplate part**: it sits at y = 0 on top of the generated ground. Or skip this and open the built place from step 5, which is the recommended route.
5. **Built place, open it once:** run `rojo build -o build/m1.rbxl`, then open `build/m1.rbxl` in Studio and playtest from there.
   - Reason: `StarterPlayer.EnableMouseLockOption = false` and `Workspace.StreamingEnabled = false` come from `default.project.json` and may not apply over a live sync.
   - To check them after a live sync, select StarterPlayer and Workspace and look at those properties in the Properties panel. Both must be false. If not, use the built place.
6. **Require-by-string check.** Shared modules use relative string requires (for example `require("./Vec3")`). If the Output window shows **require errors** (a "could not resolve" or "not a valid member" style message) when you press Play, string requires are not working in your Studio. The fallback is a darklua build step that rewrites them. **Stop and report this back**, with the exact Output text. It is a small rework, not a failure of the flight model.
7. Open View > Output before pressing Play. Press F5 (Play, not Play Here or Run).

Startup should show no red errors and no "infinite yield" or "still waiting" warnings. The ground (64 terrain tiles) is generated at startup, so allow a few seconds.

---

## 1. Flight-feel checks

Reference numbers come from the offline envelope tests. Treat them as targets, not exact values. The HUD shows speed (km/h), Mach, G, AoA, radar altitude, a throttle bar with an AB line, and an airframe health bar under the readouts.

### 1.1 Spawn
- **Do:** press Play and don't touch anything for a few seconds.
- **Look for:** you are in level flight at 900 km/h on the HUD, about 400 m radar altitude, G about 1.0, and the camera sits behind and above the jet.
- **Then:** the spawn throttle of 0.9 is military power, which is more than level flight at 900 km/h needs, so speed climbs. In an offline run (hands off, aim straight ahead) it went 900 to about 1,080 km/h at 10 s, about 1,200 km/h at 30 s, and levelled off near **1,208 km/h (Mach 0.99)** by about 45 s. The jet also climbed slowly, about 35 m in the first 30 s.
- **Right:** it feels like cruising, not like a drop or a lurch. The speed climb is smooth, with no jump.

### 1.2 Mouse steering
- **Do:** move the mouse slowly to one side, then up, then stop.
- **Look for:** the jet banks and pulls toward the reticle. When the reticle is still, the jet is still: no wobble, hunting or rocking.
- **Right:** a deliberate bank-then-pull, with the nose settling on the reticle without overshoot.

### 1.3 Hard turn at military power
- **Do:** throttle at or below the AB line (Left Shift/Left Ctrl, bar below the detent). Swing the mouse far to one side and hold it there for 10 s without Space.
- **Look for:** speed bleeds from about 900 to about **445 km/h** over a 10 s max turn (the test showed 250 to 123.5 m/s). It must at least drop below about 720 km/h. G peaks near 8.7 in testing; the test cap is 9.5. G falls as speed bleeds. AoA stays below about 25 degrees.
- **Right:** energy is expensive. You feel the jet slowing as you turn, and G holds at the cap instead of oscillating.

### 1.4 Space override: airframe damage and repair
Damage is a fraction from 0 to 100%, shown as "HEALTH nn%" with a bar. It rounds down, so it reads 100% only at zero damage. Numbers (proposals, to be tuned): damage starts above **+15 G** (or below **-5 G**) at **10% per second for each G beyond that**, so 17 G costs 20% per second. Healing is **15% per second** near a surface. There is no screen effect at any G and no loss of control, and damage doesn't change handling. These numbers and the sim logic are unit-tested. The rays, HUD and explosion have never run in Studio, so every check below is untested.

Surfaces count from 10 rays, 50 m long, sampled 30 times a second: straight down, forward, back, left, right, up, and four diagonals down. Straight-down is always world down, whatever your bank. Distance is measured from the jet's origin point, not its skin.

- **1.4a Damage starts above 15 G, with Space only.**
  - **Do:** at 400 m or higher, hold Space and pull hard. Then pull as hard as you can without Space.
  - **Look for:** without Space, G stays near 9 and health stays at 100%. With Space, health starts dropping once G passes 15. Pull 17 G and it should fall about 20% per second, so the jet should explode in roughly 5 s. The bar goes green, then orange below 50%, then red below 25%. No "PROTECTED" or "REPAIRING" tag at altitude.
  - **Right:** the first sign is a falling bar, not a screen effect.
  - **Also:** if health never drops at altitude, the jet is probably detecting itself as terrain (the rays must exclude the jet's own parts). Report it.
- **1.4b No damage at 10 m or closer from terrain.**
  - **Do:** fly level at about 8 m over the ground (or beside a canyon wall at 8 m), hold Space and pull hard past 15 G. Then do the same at about 30 m.
  - **Look for:** at 10 m or closer, health doesn't drop and "PROTECTED" shows. At 30 m it is not half the altitude rate, because repair runs at the same time and offsets the damage (the protection fades linearly from 10 m to 50 m). At 17 G you lose about 20% per second at altitude but only about 2.5% per second at 30 m. At 30 m, below about 16.5 G, health rises instead of falling.
  - **PROTECTED means:** you are past a damage onset (above +15 G or below -5 G) and repair is keeping up, so health is not falling. If you are over-G and health is still falling (for example 17 G at 30 m, or 20 G at 45 m), no tag shows.
  - **Right:** pulling hard right on the deck feels like the reward for flying low.
  - **Also:** try it banked 90° at about 30 m. The straight-down ray still points at the ground, so protection should still work.
- **1.4c Healing near walls and buildings.**
  - **Do:** take some damage at altitude first, then fly near a pillar, a canyon wall and the ground. Stay under 15 G.
  - **Look for:** "REPAIRING" shows within 50 m of any of them, and health climbs. At 10 m or closer it climbs at the full 15% per second, so from 50% it takes about 3.3 s to full. Farther out it climbs slower. The tag disappears at 100%. Healing should also continue while you pull over 15 G inside the protected range; while you do, the tag reads "PROTECTED" when repair keeps up with the damage, and no tag shows when it doesn't.
  - **Right:** the canyon walls and pillars repair you, not just the ground.
- **1.4d Explosion at 100% damage.**
  - **Do:** at altitude, hold Space and pull (or push to below -5 G) until health hits 0%.
  - **Look for:** an explosion at the jet's position and the jet disappears for 2 s, then you respawn at the air start. The explosion is visual only: no knock-back, no broken parts, no craters in the terrain. The same thing should happen when you hit a wall or the ground (see 1.7).
  - **Right:** it reads as the jet blowing up. The 20 stud blast radius may look small. That is a one-line change.
- **1.4e Respawn resets health.**
  - **Do:** after 1.4d, look at the HUD, then pull over 15 G again at altitude. Also press R mid-flight while damaged.
  - **Look for:** after respawn the bar is full and green with no tag and no warning, with no single-frame flicker of PROTECTED or REPAIRING. Destroying the jet again should take the full time. R mid-flight also resets health to 100%. If the second death is much faster than the first, the damage carried over.
  - **Right:** every respawn is a clean jet.
- **1.4f Warning text and flash.**
  - **Do:** descend toward flat ground from altitude, then fly along a canyon wall at 20 to 40 m with the ground well below you.
  - **Look for:** "LOW ALTITUDE" appears at about 50 m when the ground is the nearest surface, flashing at a steady 3 Hz in amber. The flash rate does not change with distance (owner decision). It turns solid red at 10 m or closer. Beside the wall, with the wall nearer than the ground, it reads "TERRAIN". It shouldn't flash erratically, even after 10 minutes of play. It shouldn't overlap the OVERRIDE label or the aim reticle.
  - **Right:** it's noticeable without being a distraction, and the switch to solid red tells you that you are in the full repair and protection zone.
  - **Also:** the warning distances come from the aircraft config, the same numbers as the repair zone. During the 2 s after a crash, a stale warning may still flash. Note whether you see it.

### 1.5 Low speed: stall
- **Do:** press Left Ctrl to cut the throttle and slow down. The test started the override stall at 120 m/s (432 km/h); try from around there, hold Space and pull hard.
- **Look for:** in the test, AoA passed 30 degrees at about 1 s into the override pull. What the jet then does (nose drops, wobbles, won't hold the pull) is not tested; describe what you see.
- **Right (untested expectation, for you to judge):** a mushy, departing stall rather than an arcade "speed floor" or a hard stop, with recovery costing real altitude.

### 1.6 Afterburner and top speed
- **Do:** raise the throttle past the AB line. The HUD shows "AB" once the engine itself has spooled past the line, a moment after the throttle bar crosses it, because the label follows engine spool and not the throttle setting. Cutting the throttle back below the line leaves "AB" on for a moment while the engine spools down. Fly level or in a shallow dive and wait.
- **Look for:** acceleration with a long tail. The test checked Mach 1.05 to 1.25 after 120 s from 250 m/s with altitude hold, and measured **Mach 1.211**. The time to reach Mach 1.1 was never measured, so note how long it takes you (the original target was roughly 1 to 2 minutes).
- **Right:** it doesn't snap to a limit. Acceleration visibly slows near the top (transonic drag), and the FOV widens as Mach approaches 1.

### 1.7 Obstacles and crashes
- **Do:** fly the pillar slalom (10 cylinders zig-zagging at x = +/-600, heading -Z), then the canyon (400 m between walls, 3 km long, starting about 900 m after the last pillar). Also deliberately hit the ground, a pillar and a canyon wall.
- **Look for:** every touch of a wall, pillar or ground crashes you: an explosion appears at the contact point, the jet disappears for 2 s, then respawns. You must never crash without touching something, and never pass through a wall at 250 to 350 m/s. Collision uses a box that encloses the visible model (see "Crash geometry" in section 2), so a belly or wingtip that clears the ground in the picture should not crash. The explosion is the same one used for 100% damage (see 1.4d).
- **Right:** hits feel fair and consistent. The jet stays flyable at the spawn start with no false crash on respawn.

### 1.8 Respawn
- **Do:** press R while flying, and again during the 2 s after a crash while the jet is hidden.
- **Look for:** an instant respawn at the air start, with the camera snapping behind the jet (no long swoop). R typed into chat must not respawn.

### 1.9 Overall feel
- **Do:** fly freely for 10 to 15 minutes.
- **Right:** heavy, responsive but not twitchy, and it carries momentum. Note anything that feels arcade-like (instant turns, speed that never bleeds, a jet that holds a heading by itself, floating). A note is more useful than a diagnosis.

### 1.10 Keyboard flight and free look
- **Do:** at altitude, hold S to pull up, then try W, A/D and Q/E one at a time. While holding a key, move the mouse around. Then let go of all keys with the camera looking well away from the nose. Finally, press Enter to open chat and type a message containing W, A, S, D, Q, E and spaces, using Shift for capitals.
- **Look for:** the keys fly the jet directly: S raises the nose, W lowers it, A/D roll left/right, Q/E yaw left/right. A tap gives a small, smooth movement, not a slam: each axis ramps to full in a quarter of a second and returns to centre in about a sixth of a second. While any of those keys is held, "MANUAL" shows just below where OVERRIDE appears, and the mouse only moves the camera and the reticle; it does not steer. On release, MANUAL disappears and the jet turns toward where the camera is looking. Left Shift/Left Ctrl throttle and Space override work the same in both modes. Typing in chat doesn't fly the jet: the throttle bar doesn't move, and neither OVERRIDE nor MANUAL shows.
- **Right:** keys feel like holding a stick, free look feels like turning your head, and letting go hands control back to the mouse without a jolt.

---

## 2. Things specifically to judge

Each of these is a known risk the reviews flagged but the offline tests can't judge. Mark each as OK, odd or bad.

- **Low-speed G onset:** at 150 m/s half stick reached only 4.4 G after 4 s. Is the pull too slow to arrive when you are slow? (Probably the AoA-limited regime.)
- **Rolling 9 G pull:** does G bobble (cycle up and down) while rolling in a sustained pull? The pitch-rate estimate drops inertia coupling.
- **Roll reversals:** when you are inverted with the aim below you, or the aim is behind you at 150 m/s, the jet may do 2 or 3 roll reversals before settling. Is this ugly or acceptable?
- **180 degree aim flick:** the camera offset springs linearly, so the camera may clip through the jet model for a frame or two. Is it distracting?
- **Aim re-level after a loop:** the aim rolls back upright with a 1 s time constant, fading near vertical, so it takes about 3 s to settle once you come over the top. This changes what "mouse up" means mid-roll. Is that comfortable, or should it hold off while inverted?
- **Idle glide:** with throttle at zero and no input, does it glide too floaty (too little drag, too much lift)?
- **Crash geometry:** collision now sweeps a box that rotates with the jet and matches the visible model's outer size: 9.1 m wide (wingspan), 4.5 m tall (belly to fin tip) and 15 m long. Crash clearance should now match the visible model: the explosion appears with the nose, belly or wingtip touching the surface it hit, not sunk into it and not short of it. The box is a bounding box, not the jet's shape, so the empty corners still count: the space beside the nose out to wingtip width, and the space above the nose up to fin-tip height. A low pass over a pillar top or a wall edge just ahead of the wings may crash without the jet visibly touching. Do hits look fair, and do the box corners ever crash you unfairly?
- **Cursor stays locked:** the mouse stays centred the whole time, including after alt-tab, clicking, or respawn.
- **Left Shift doesn't toggle shift-lock:** holding Left Shift for throttle up must not show Roblox's shift-lock icon or change the camera.
- **Ctrl+Space:** throttling down (Left Ctrl) while holding the override (Space) is Ctrl+Space. On Windows it toggles the IME for Chinese, Japanese and Korean input, and on macOS it switches the input source. Does it get in the way?
- **Sticky Keys:** tapping Left Shift five times quickly can open the Windows Sticky Keys prompt. Does it happen when you nudge the throttle?
- **Studio shortcuts:** in Studio, keep "Respect Studio shortcuts when game has focus" off, or Ctrl+D or Ctrl+S may fire while you throttle down and fly with D or S.
- **Do the distances and rates feel right?** The 50 m and 10 m distances, the 10% per second per G damage rate and the 15% per second repair rate are all proposals. Is 50 m too much or too little warning at 1,000 km/h? Does repair take too long or too short? Does the 5 s death at 17 G feel too fast, too slow or right? Answer in numbers if you can. They are config values and cheap to change.
- **Explosion look:** does the burst look like an explosion at your speed, or too small?
- **Yaw and sideslip in turns:** yaw stays active far from the nose, steady-turn sideslip doubled (still under 1 degree), and the rudder tracks only about 8.5 to 8.9 degrees of a 10 degree command. Does the jet look crabbed or skid in turns?
- **UIStroke errors:** does Output show errors mentioning `UIStroke.BorderStrokePosition` or `Enum.BorderStrokePosition`? The API was checked only against type definitions.

---

## 3. How to report back

Copy this, fill it in, and send it. Short is fine.

```
Setup: [ok / problem at step N]  require errors in Output: [none / pasted text]
EnableMouseLockOption=false and StreamingEnabled=false applied: [yes / no]
Other Output errors or warnings (paste): ...

Flight checks 1.1 to 1.9 (1.4a to 1.4f for airframe damage):  [ok / not ok + what you saw, with numbers]
  1.1 ...
Judgments from section 2: [OK / odd / bad + a sentence each]

Overall feel (heavy? momentum? arcade moments?): ...
Anything else: ...
```
