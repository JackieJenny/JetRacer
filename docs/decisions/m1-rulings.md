# M1 rulings: decisions made while building the flyable F-16

These are the calls the build controller made during milestone 1 when the plan text didn't fit, was ambiguous or was wrong. They come from the build ledger, in the order they were made. Each entry says what was decided, why, and what it costs if the call turns out to be wrong.

The last section lists the decisions that differ from the spec or plan text. The section after that, "M1.1 owner changes", records the airframe-damage change that replaced the pilot G model.

## Rulings in order

1. **No `git init` in Task 1.**
   - **Decided:** Task 1 skipped `git init`, because the repo already existed with a docs commit. All work went on the branch `m1-flyable-f16`.
   - **Why:** re-initializing would have thrown away the existing history.
   - **Cost if wrong:** none.

2. **The Studio check for string requires moved to your playtest.**
   - **Decided:** Task 1's Studio smoke check (do `require("./Vec3")`-style requires work in Roblox?) moved to your M1 playtest, checklist step 0.6.
   - **Why:** the build ran headless, with no Studio. The plan already names the fallback, a darklua build step.
   - **Cost if wrong:** if Roblox rejects string requires, the shared modules need a darklua build step. That is a small rework, not a flight-model change.

3. **`PilotState` shape fixed early.**
   - **Decided:** Task 4's `Types.luau` declares `PilotState = { reserve, redout, unconsciousTime, conscious }`, exactly as Task 8's interface describes it.
   - **Why:** Task 4 creates the types before Task 8 builds the pilot model, so the shape had to be agreed first.
   - **Cost if wrong:** none.

4. **The mouse-aim instructor lives in `src/shared`, not `src/client`.**
   - **Decided:** it is at `src/shared/Control/MouseAimInstructor.luau` instead of `client/Input`.
   - **Why:** it is pure code that must require shared modules by relative string paths, and those only resolve within one folder tree. Being in shared also lets Lune test it. The spec's intent, a pure instructor behind the `StickInputs` interface, is kept.
   - **Cost if wrong:** moving one file.

5. **HUD text formatters live in `src/shared/HudFormat.luau`.**
   - **Decided:** the pure formatters (speed, Mach, G, and later AoA and radar altitude) live in shared and are Lune-tested. `client/UI/Hud.luau` uses them.
   - **Why:** the same folder-tree reason as ruling 4, and it keeps the pure code apart from the UI code.
   - **Cost if wrong:** moving one file.

6. **Studio-only scripts require shared modules by instance path.**
   - **Decided:** client and server scripts use `require(ReplicatedStorage.Shared.X)`.
   - **Why:** they only ever run in Roblox, never in Lune, so they don't need string requires.
   - **Cost if wrong:** none.

7. **No `init.luau` files in shared.**
   - **Decided:** every shared module is a plain file.
   - **Why:** string requires treat `init.luau` folders differently in Lune and Roblox. Avoiding them avoids the difference.
   - **Cost if wrong:** none.

8. **Strict types are checked with `luau-analyze`.**
   - **Decided:** the Task 5 builder installed `luau-analyze` and type-checks `src/shared` with it. Task 5 also got the axis-mapping and side-force sign notes up front.
   - **Why:** without a type checker, the `--!strict` types were never actually checked.
   - **Cost if wrong:** one extra setup step. Note: `luau-analyze` exits 0 even when it finds errors, so any output counts as a failure.

9. **A high-angle-of-attack drag term was added.**
   - **Decided:** drag gets an extra flat-plate-like term, `highAlphaDragCoefficient · sin²α` (1.2 for the F-16).
   - **Why:** plain `CD0 + k·CL²` drag badly underestimates drag after the stall. That would make stalls arcade-like, which the spec lists as an anti-goal.
   - **Cost if wrong:** one coefficient to retune.

10. **Side-force sign corrected.**
    - **Decided:** with positive sideslip (wind from the right), side force points to body −X, opposing the sideslip.
    - **Why:** an earlier controller note said +X. That was a sign error. Standard physics has CYβ < 0.
    - **Cost if wrong:** none.

11. **The "lift near trim" test runs at 10,000 m.**
    - **Decided:** the test checks lift at 10,000 m (1.22 × weight) instead of sea level (3.59 × weight).
    - **Why:** the plan's band was meant as a trim sanity check. At sea level, 5° angle of attack is far above trim, so the band could never hold there.
    - **Cost if wrong:** none.

12. **Reversed airflow is continuous.** (This one is recorded as "Ruling (Task 5 Important #1, plan-mandated)" in the ledger.)
    - **Decided:**
      - the F-16 lift table now covers the full circle, angle of attack −180° to 180°. Outside the measured −20° to 90° rows, it uses flat-plate-like values: zero at ±180° and −90°, shaped like 0.9 · sin 2α;
      - static pitch moment uses Cmα · sin α instead of Cmα · α. The two are almost identical near 0, but sin α is zero at ±180° and still restoring at 90°.
    - **Why:** tail slides and other reversed flow are in scope. A lift table that clamped at −20°, or a pitch moment that grows without limit, would produce fake behaviour.
    - **Cost if wrong:** retune a few table rows.

13. **The fly-by-wire may evaluate the aerodynamics itself.**
    - **Decided:** the FBW calls `Aerodynamics.compute` on the current state to estimate how fast angle of attack and pitch rate are changing, and uses those as damping terms.
    - **Why:** the simpler law the controller first proposed ("add the error to the command, plus a rate term") was shown not to damp in closed loop. The extra evaluation stays pure and deterministic and adds no new state.
    - **Cost if wrong:** performance only, one extra aero evaluation per step.

14. **The angle-of-attack margin caps the G error.**
    - **Decided:** near the AoA limit, the margin caps the G error. It doesn't scale it.
    - **Why:** the scaling version oscillated.
    - **Cost if wrong:** none.

15. **The pilot's G tolerance uses a continuous-recovery model.**
    - **Decided:** the pilot's reserve always recovers at `0.1 · (1 − reserve)` per second, at any G, while G above 5 drains it. This replaces "refill only below the onset G".
    - **Why:** a reserve that only refills below onset can't meet both targets at once: 6 G survivable for 60 s, and 9 G causing G-LOC within 15 s. The brief already asked for an equilibrium model.
    - **Cost if wrong:** retune the constants.

16. **Dutch roll was fixed at its source, in the FBW and airframe.**
    - **Decided:** Task 10's first fix round went into `FlyByWire.luau` and `F16.luau` to stop a sustained side-to-side wobble (Dutch roll and wing rock) with the stick held still. The sideslip gain went from 2 to 0.6, and the yaw damper from 0.3 s to 0.6 s. New tests were required:
      - a fixed-stick damping test: a 10° sideslip with the stick released must settle below 2° within 5 s, at 150 and 250 m/s and at 1,000 and 3,000 m;
      - closed-loop tests for an aim just off directly behind, and for an inverted jet with the aim ahead.
      
      All earlier FBW and envelope tests had to pass unchanged.
    - **Why:** the real F-16 FBW damps yaw and roll strongly. Wing rock with the stick still feels fake, which is an anti-goal. Patching it in the instructor would have hidden it, not fixed it.
    - **Cost if wrong:** an FBW retune.

17. **The test area was rearranged to fit.**
    - **Decided:**
      - the pillar slalom zig-zags between x = +600 and x = −600. Consecutive pillars are 1,500 m apart in a straight line, which puts them 900 m apart along −Z;
      - the canyon runs from z = −4,500 to −7,500.
    - **Why:** the plan's straight-line numbers didn't fit the 16 km ground with a canyon. The intent, a slalom followed by a canyon, is kept.
    - **Cost if wrong:** changing a few constants.

18. **A temporary follow camera was accepted.**
    - **Decided:** Task 11 used a simple follow camera until Task 12 replaced it.
    - **Why:** without it the jet was invisible during the interim.
    - **Cost if wrong:** none. It was replaced.

19. **Mouse aim can loop.**
    - **Decided:** the aim is now an unclamped orientation (a quaternion) that mouse movement rotates about its own axes, War Thunder-style. It replaces the plan's world yaw and pitch clamped to ±89°. Task 12 owns it together with the camera.
    - **Why:** spec §8.3 says you point anywhere and the instructor flies there. A ±89° clamp makes loops impossible.
    - **Cost if wrong:** reworking the aim.

20. **Some client interfaces differ from the plan's signatures.**
    - **Decided:**
      - `ChaseCamera:update` takes the jet position, the aim orientation, Mach and dt. It needs the aim's up direction to go over the top, and it uses the rendered pose to avoid jitter;
      - `Hud.new` takes `playerGui` and a radar ignore list;
      - `Hud:update` gets an input-state table and the jet position;
      - there are extra formatters for AoA and radar altitude;
      - `Engine` exports `AFTERBURNER_THRESHOLD`.
    - **Why:** each change follows from an earlier ruling or from which module owns the data.
    - **Cost if wrong:** none.

21. **Overstated claims in the checklist were fixed.**
    - **Decided:** minor review findings 1 to 8 on the playtest checklist were fixed in a fix round, not deferred. Findings 9 and 10 were fixed too.
    - **Why:** those findings were feel claims the tests never checked, or claims they overstated. CLAUDE.md requires honest reporting, and the checklist is what you judge from.
    - **Cost if wrong:** none.

22. **What the final fix wave covers.**
    - **Decided:** the final whole-branch review's findings 1, 2, 3, 4, 5, 6, 7 and 9 are fixed in one wave:
      - the instructor reads the FBW limits from config;
      - stick inputs are sanitized inside the shared step;
      - collision is a box;
      - dead code is removed;
      - the HUD "AB" label follows engine spool;
      - the spawn spool constant is renamed;
      - test labels are fixed and `luau-analyze` covers `tests`;
      - checklist corrections and this file.

      Findings 2 and 3 were pulled forward from "before M2". Finding 8 (wider constant consolidation) and finding 10 (an untested override-plus-instructor case) are deferred to M2. Gravity was still consolidated into one place, because item 1 needed it.
    - **Why:** findings 2 and 3 are cheap now, and both are spec anti-goals: unsanitized inputs would allow cheated times once M2 re-simulates runs on the server, and the sphere's 4 m belly gap meant dying to things you didn't hit.
    - **Cost if wrong:** a larger fix wave.

## Decisions that differ from the spec or plan text

- **Full-circle lift table** (ruling 12). The plan asked for lift rows from −20° to 90°. The table now covers −180° to 180°, with flat-plate-like values outside the measured range.
- **Cmα · sin α** (ruling 12). The plan's linear Cmα · α was replaced with Cmα · sin α. It is the same near zero but stays bounded and restoring at large angles.
- **Pilot reserve equilibrium model** (ruling 15). The pilot model recovers continuously at all G instead of refilling only below the onset G.
- **Instructor and HudFormat in `src/shared`** (rulings 4 and 5). The plan put the instructor in `client/Input` and the formatters inside the HUD module.
- **Quaternion aim instead of the ±89° clamp** (ruling 19). The aim is unclamped, so loops work.
- **Zig-zag test area** (ruling 17). The pillars zig-zag at x = ±600 and the canyon sits further down −Z, instead of the plan's straight-line layout.
- **FBW damping law and gains** (rulings 13, 14 and 16). The plan described a PI loop on G error scaled by the AoA margin. What was built:
  - pitch: an integral on G error plus damping on AoA rate and pitch acceleration. The AoA-rate estimate comes from an aerodynamics evaluation. The AoA margin caps the G error rather than scaling it, and the gains are scheduled with airspeed squared;
  - roll: a feed-forward deflection plus roll-rate feedback;
  - yaw: a sideslip command with feed-forward, a sideslip gain of 0.6 and a 0.6 s yaw damper, retuned against Dutch roll.
- **1 stud = 1 m.** This matches the spec, where it is an owner decision, and the plan. It is listed here because it shapes everything visible: model sizes, test-area distances and the collision box are in meters and equal in studs. Every conversion still goes through `Units`, so changing the scale is a single constant.
- **Box collision** (final fix wave, ruling 22). The plan specified a 5 m collision sphere (`collisionRadiusM = 5`). The spec allows "a sphere or block roughly the size of the jet".
  - **What changed:** `F16.collisionBox` holds a box matching the visible model's outer size: 9.144 × 4.5 × 15 m, centred 1.45 m above the model pivot. Each step it is swept with `workspace:Blockcast`, oriented as the jet was at the start of that step.
  - **Why:** the sphere left about 4 m of empty space under the belly that still counted as a crash.
  - **Cost if wrong:** the box is a bounding box, so its empty corners can still register a hit: beside the nose out to wingtip width, and above the nose up to fin-tip height. If that feels unfair in playtest, the fix is several smaller boxes. That would be a change to `Collision.sweep`, not to the flight model.

## M1.1 owner changes: airframe damage replaces the pilot G model

Design: [docs/superpowers/specs/2026-12-08-airframe-damage-design.md](../superpowers/specs/2026-12-08-airframe-damage-design.md). It supersedes the "No airframe damage" and "Pilot G model" owner decisions in M1 spec §8.2 (greyout, blackout, G-LOC, redout, the G screen effects and the loss of control).

### What you decided

- **Over-G costs the jet, not the pilot.** No greyout, blackout, tunnel vision, redout or loss of control. There are no G screen effects at all.
- **Damage starts above +10 G.** Normal flying is capped near 9 G by the fly-by-wire, so in practice you only take damage by holding Space.
- **Damage doesn't change handling.** At 100% the jet explodes, the run ends and you respawn, as in a crash.
- **Flying close to any surface repairs the jet** (ground, mountainsides, canyon walls, buildings, other parts).
- **Flying close to a surface protects it.** Pulling high G near a surface does no damage.
- **A low-altitude warning** shows on the HUD when you are low or close to terrain.

### What I proposed and you haven't judged yet

These are the builder's numbers. All are config values in `F16.airframe`, so retuning is cheap.

- **Damage rate:** 10% per second for each G above 10 (12 G costs 20% per second).
- **Negative G:** damage below -5 G at the same rate.
- **Proximity:** full effect at 10 m or closer, falling linearly to nothing at 50 m, measured from the jet's origin point.
- **Repair:** 15% per second at full proximity, less farther out. Repair continues while you pull over 10 G.
- **Protection:** damage is multiplied by (1 minus the proximity factor), so at 10 m or closer there is none.
- **HUD:** health bar green above 50%, orange from 50% to 25%, red below 25%, with REPAIRING and PROTECTED tags and a LOW ALTITUDE or TERRAIN warning (no sound).

### Rulings made during this change

Each entry gives what was decided, why, and what it costs if wrong. What is unit-tested and what needs a Studio playtest is stated in each entry, and the whole list is also in the checklist (section 1.4).

1. **A separate branch.**
   - **Decided:** the work is on `airframe-damage`, branched from `m1-flyable-f16`. You hadn't yet chosen how to merge M1.
   - **Why:** it leaves M1 untouched until you choose.
   - **Cost if wrong:** none.

2. **The client was broken between two tasks.**
   - **Decided:** after the shared simulation changed (Task 2) and before the client was rewired (Task 3), the client still required the removed `PilotG` module and would have errored at runtime. It was accepted because both tasks land before you see any of it.
   - **Why:** the shared code and the client can't be changed in one step.
   - **Cost if wrong:** none. The Task 2 commit alone can't run in Studio. With Task 3 in, the branch no longer requires `PilotG`, but it has never been run in Studio, so that it starts cleanly is unverified.

3. **Every crash makes a visual-only explosion, and the jet disappears for 2 s.**
   - **Decided:** hitting terrain and reaching 100% damage both spawn a Roblox `Explosion` with no blast pressure, no joint destruction and no craters. The jet is hidden for 2 s, then respawns visible. This replaced the earlier red freeze.
   - **Why:** the design says the jet "explodes". A red freeze doesn't read as an explosion, and a wall hit exploding too keeps both crash causes the same.
   - **Tested:** compiles and `rojo build` passes. The effect has never run, so what it looks like is a playtest item (checklist 1.4d and 1.7).
   - **Cost if wrong:** one effect to restyle. The 20 stud radius may look small.

4. **The warning distances come from the aircraft config.**
   - **Decided:** the HUD warning uses the same 50 m and 10 m values as the repair and protection zone (`F16.airframe`), not its own copies.
   - **Why:** you'll tune the distances, and two copies would let the warning and the repair zone disagree.
   - **Tested:** unit tests check the thresholds, the flash rate at 50 m, 10 m and 5 m, and a NaN distance. The flash look is a playtest item (checklist 1.4f).
   - **Cost if wrong:** the function takes one more argument. The 2 Hz and 8 Hz flash rates are still HUD constants, not config.

5. **Displayed health rounds down.**
   - **Decided:** 100% shows only at zero damage, so 0.4% damage reads 99%.
   - **Why:** rounding to nearest could show "HEALTH 100%" next to a REPAIRING tag, which contradicts itself.
   - **Tested:** unit-tested, including the float case where 90% damage must read 10%.
   - **Cost if wrong:** none.

6. **The straight-down ray points at world down.**
   - **Decided:** the downward ray follows the world, not the jet's belly. The other nine rays rotate with the jet.
   - **Why:** "low altitude" should mean the ground below you even when banked at 90 degrees.
   - **Tested:** the ray directions are unit-tested. The banked case is a playtest item (checklist 1.4b).
   - **Cost if wrong:** one direction to change.

7. **Proximity measured on the client, sanitised in the shared step.**
   - **Decided:** the client sends the nearest-surface distance as a step input. The shared step turns NaN or infinite values into "nothing nearby" and clamps negatives to 0. Damage is clamped to [0, 1] and "destroyed" stays set until respawn.
   - **Why:** it keeps the simulation deterministic and stops a bad ray result from corrupting damage.
   - **Tested:** unit-tested with NaN, negative infinity and -20 m. It is still client-trusted. Until M2 repeats the rays on the server, a cheating client could claim to be near the ground. That is not fixed by this change.
   - **Cost if wrong:** the server check in M2 becomes essential to trusted times.

8. **The 10 rays are sampled at 30 Hz and exclude the jet.**
   - **Decided:** 300 raycasts per second. The jet's own parts are excluded, or it would always be "near terrain".
   - **Tested:** not testable offline. Self-exclusion, frame rate and the rays hitting walls and buildings are playtest items (checklist 1.4a and 1.4c).
   - **Cost if wrong:** if self-exclusion fails, no damage ever accrues. That is easy to spot.

9. **Hud and sensor changes outside the plan.**
   - **Decided:** the HUD's `update` takes the airframe state, the latest proximity reading and the frame time. Respawn now clears the last telemetry so a stale PROTECTED tag can't show on a fresh jet. The flash phase accumulates frame by frame so the rate can change smoothly.
   - **Why:** each follows from the reset and flash checks above.
   - **Cost if wrong:** none.

10. **PROTECTED means over-G without losing health.**
    - **Decided:** the PROTECTED tag shows only when you are past a damage onset (above +10 G or below -5 G) and the net airframe change is zero or better, that is when damage rate × (1 − P) is no more than repair rate × P. Otherwise REPAIRING shows when you are near a surface, damaged and the net change is a gain, and no tag shows in every other case. The net change is computed in one place, `AirframeDamage.netDamageRatePerSecond`, which both the damage step and the HUD use. The HUD passes it the proximity factor from the step's telemetry, the same value the damage step used.
    - **Why:** before this fix, PROTECTED showed whenever you were over-G anywhere inside 50 m. At 15 G and 45 m the jet was losing about 42% per second with PROTECTED on screen.
    - **Tested:** unit-tested, including 15 G at 45 m (no tag), 12 G at 10 m (PROTECTED), 12 G at 30 m (no tag, a net loss of 2.5% per second) and 11 G at 30 m (PROTECTED). How the tag reads in flight is a playtest item (checklist 1.4b and 1.4c).
    - **Cost if wrong:** one condition to change in `HudFormat.airframeStatus`.

11. **Negative-infinity proximity means nothing nearby.**
    - **Decided:** the step's proximity sanitiser now uses the same finite check as the stick inputs, so NaN and both infinities become "nothing nearby" (P = 0), and finite negatives clamp to 0.
    - **Why:** before this fix only NaN was caught. Negative infinity clamped to 0 m, which gave full protection and full repair, the opposite of what the spec says.
    - **Tested:** unit-tested (ruling 7).
    - **Cost if wrong:** none.

12. **The ray range is tuned in one place.**
    - **Decided:** the proximity sensor takes its ray length from `F16.airframe.proximityRangeMeters`, passed in by the jet controller. The separate `RAY_LENGTH_METERS` constant and its guard test are gone.
    - **Why:** you'll tune the range, and two copies could disagree.
    - **Tested:** the sensor is client code, so this wiring is not unit-tested; it compiles and `rojo build` passes. The 50 m warning appearing where expected is a playtest item (checklist 1.4f).
    - **Cost if wrong:** none.

13. **The M1 checklist's G-LOC and G-effect items are removed.**
    - **Decided:** those checks are gone from the M1 checklist.
    - **Why:** the pilot model and the G screen effects they checked are removed by this change.
    - **Cost if wrong:** none.

### What the unit tests cover, and what they don't

- **Unit-tested (Lune, headless):** the damage and repair maths, including the net damage rate; onset at exactly 10 G and -5 G (no damage) and just past it (10.5 G and -5.5 G); the proximity factor; clamping, the destroyed latch and damage just below 1 not destroying; healing at zero damage; sanitising of NaN, negative-infinity and negative proximity values; the proximity ray directions; that the config's proximity band and rates are sane; and the HUD text, colour bands, PROTECTED and REPAIRING rules, warning thresholds and flash maths.
- **Not unit-tested:** that the pilot model is gone (it was deleted with its tests, not checked by a test), and all client code.
- **Never run in Studio:** the ray sensor and its range, self-exclusion, the HUD bar and warning layout, the explosion, hiding the jet, and the respawn reset. Checklist section 1.4 and the airframe items in section 2 cover all of these.
- **Judgement calls for you:** whether 50 m and 10 m, 10% and 15% per second feel right (checklist section 2).

### Minor review findings

Left as they are:

- Unit-conversion mistakes in the ray sensor would be invisible, because 1 stud is 1 m. Tuning the range is now one place (ruling 12).
- The HUD requires a type from the client sensor module and its update call has many parameters.
- A stale warning may flash during the 2 s crash window.

Fixed after the final review:

- The proximity factor and the warning flash rate divide by (range − full-proximity distance), which would be a divide by zero if the two were equal. The config is now checked by a unit test: `0 <= fullProximityMeters < proximityRangeMeters`, and every rate is positive.
- The sanitising test had a case that fed in positive infinity and compared it with positive infinity, which proved nothing. It now feeds in negative infinity and expects "nothing nearby" (ruling 11).

## M1.2 owner changes

- **Damage onset raised to +15 G** (was +10 G). Only `F16.airframe.positiveDamageOnsetG` changed. The negative onset stays at -5 G. Every unit test that used a positive G value was shifted up by 5 G, so it checks the same maths at the new onset. A check that reverted the onset to 10 G made 7 tests fail, so the tests pin it.
- **The proximity warning flashes at a fixed 3 Hz** at every distance, and is still solid red within 10 m. The 2 to 8 Hz speed-up was removed. 3 Hz is the builder's pick and is a single constant in `HudFormat`.

## M1.3 owner changes

Design: [docs/superpowers/specs/2026-12-08-keyboard-controls-design.md](../superpowers/specs/2026-12-08-keyboard-controls-design.md).

- **Keyboard flight with free look.** While any of W, A, S, D, Q or E is held, the keys fly the jet directly and the instructor is bypassed: W/S pitch nose down/up, A/D roll left/right, Q/E yaw left/right. The mouse keeps rotating the aim in both modes and the camera follows the aim, so while keys are held the mouse is free look. On release the instructor resumes toward the current aim, so the jet turns toward where the camera is looking.
- **Key ramp** (builder's proposal): each axis moves toward its key target at 4 per second while a key on that axis is held, and returns toward 0 at 6 per second when none is. Both keys on one axis gives a target of 0. The ramped axes keep decaying while the instructor drives, so re-entering manual starts from centre, and they reset on respawn.
- **Throttle moves to Left Shift (up) and Left Ctrl (down)** at the existing 0.5 per second. W/S no longer change the throttle.
- **The limiter override moves from Shift to Space** (hold), because Left Shift is now throttle. R stays respawn.
- **HUD:** a "MANUAL" tag shows just below the OVERRIDE label while keys are in control.
- **Chat:** flight, throttle and override keys are ignored while a text box (chat) has focus.
- The ramp and the manual-mode rule live in `src/shared/Control/KeyboardStick.luau` and are unit-tested. The key wiring, controller switch and HUD tag are wiring and UI, so per the testing rule they are checked in playtest (checklist 1.10), not by unit tests.

## M1.7 owner changes (scroll throttle and boost)

- **Throttle is on the scroll wheel.** Each notch moves it 0.05 (builder's proposal; 20 notches full range), scroll up = more. It starts at 0.9 and resets on respawn. **Left Shift and Left Ctrl no longer change the throttle**: this supersedes the throttle part of M1.3 and the keyboard-controls design.
- **Boost: hold Left Shift.** While held it adds extra thrust of (`boostThrustMultiplier` - 1) times the afterburner thrust, scaled by air density. The multiplier is 2, so boost roughly doubles afterburner thrust, whatever the throttle is. There is no charge or cooldown. Both are builder's proposals to tune in playtest.
- **Boost costs health by the same rules as over-G.** It deals `boostDamagePerSecond` = 0.15 per second (about 6.7 s from full health to destroyed) and adds to any over-G damage. Within 100 m of terrain it deals nothing and the airframe repairs, exactly like over-G (M1.6). Beyond 100 m it takes the full rate.
- **HUD:** a BOOST tag shows while the key is held. Inside the 100 m zone the airframe status reads PROTECTED while boosting.
- **Anti-cheat:** `boost` is sanitised in the shared step (only `true` counts), so the server re-simulation in M2 cannot be fed a non-boolean.
- **Measured in the real simulator** (instructor flying straight, full throttle, sea-level-ish): from 250 m/s, 12 s later it reaches 454 m/s (Mach 1.34) boosted against 353 m/s without; from 150 m/s it reaches 412 m/s against 292 m/s.

## M1.3 per-axis keyboard override (2026-12-09)

Design: [docs/superpowers/specs/2026-12-08-keyboard-controls-design.md](../superpowers/specs/2026-12-08-keyboard-controls-design.md) (revision 2026-12-09). Plan: [docs/superpowers/plans/2026-12-09-per-axis-keyboard-override.md](../superpowers/plans/2026-12-09-per-axis-keyboard-override.md).

- **Owner decision: keys override per axis, as in War Thunder.** This replaces the M1.3 rule that any flight key took all three axes and bypassed the instructor. Research into War Thunder's mouse aim found that the instructor always flies the plane, a key overrides only its own axis (bank with A/D while the instructor keeps pulling toward the mouse), and the aim point is not moved by keys, so the plane returns to it on release.
- **Blend (builder's proposal):** each axis has a key authority from 0 to 1, and its stick is `instructor × (1 − authority) + key × authority`. On a key press the authority goes to 1 and the key value is seeded from that axis's last output, then ramps at 4 per second, so there's no jump. With no key held, the key value and the authority both fall at 6 per second, blending back to the instructor in about 0.17 s. Both keys on one axis count as held with target 0. The mixer resets on respawn and crash.
- **Ruling during the build:** the plan's draft test bounded one release frame's step at `12 × dt`. With both the key value and the authority falling at 6 per second the true bound is `6 × dt × (|key − instructor| + 1)`, up to `18 × dt`. The test now uses that derived bound. The blend is continuous either way; this only corrected the test's arithmetic.
- **HUD:** the MANUAL tag lists the held axes (`MANUAL PITCH ROLL YAW`) and uses a wider label so the longest text fits.
- **Unchanged:** `MouseAimInstructor`, fly-by-wire, the simulator, `StickInputs`, `InputReader`, the scroll throttle, boost and the Space override.
- The mixer lives in `src/shared/Control/KeyboardStick.luau` and is unit-tested (10 tests). The controller wiring and HUD tag are checked in playtest (checklist 1.10).
