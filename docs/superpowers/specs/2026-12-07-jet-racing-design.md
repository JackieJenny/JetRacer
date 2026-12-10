# Low-Altitude Jet Time Trials (Roblox) — Design

Date: 2026-12-07
Status: Approved by owner (2026-12-07)

## 1. Intent and why

A Roblox game where players fly **modern fighter jets** through **low-altitude courses**, like canyons, valleys and terrain-hugging routes, and compete for the **fastest time on each map**.

The defining quality is the **flight feel**. It should borrow War Thunder's: realistic, energy-based physics where jets carry momentum, bleed speed in hard turns, can stall, are G-limited, and feel heavy and distinct from each other. Without that feel the game has no reason to exist. Racing structure, maps and leaderboards all serve it.

The owner is a CS graduate who is new to Roblox and Luau and wants to learn both through this project. The codebase should be clean, typed and readable, a good place to learn idiomatic Roblox architecture, and not a pile of Studio-pasted scripts.

## 2. Goals (first playable version, v1)

- One jet (**F-16**) that flies with a custom 6-degree-of-freedom flight model at War Thunder "Realistic"-style fidelity.
- **Mouse-aim controls**: the player points the camera or cursor, and an "instructor" controller works out the stick inputs that point the nose there. The physics stay fully realistic underneath. Hard maneuvers bleed energy, and holding Shift lifts the fly-by-wire limits so you can stall and over-G (at the pilot's expense).
- One **low-altitude map** with an ordered series of checkpoint gates, a start and a finish.
- **Solo time trials**: start a run, fly the gates in order, get a time. Personal bests are saved.
- A **global leaderboard per map** (split by jet and flight-model version, see §8.11).
- **Other players in the server are visible flying** their own runs, with smooth motion. There's no head-to-head racing in v1.
- **Server-authoritative timing**: the server decides whether a run is valid and what time gets recorded.

## 3. Non-goals (v1), planned for later

These are out of scope now, but the architecture must not block them:

- **Manual controls** (direct pitch/roll/yaw from keyboard or joystick, like War Thunder Simulator). The flight model takes raw stick inputs, so manual mode only replaces the input source.
- **Live head-to-head racing**: shared countdown, race lobby, synchronized start.
- **Ghost replays** of top runs. The deterministic simulation and recorded inputs/states make this feasible.
- **More jets** (Su-27, F-15 and others) as data and config only, with no new flight code.
- **More maps.**
- **Mobile and console controls.** v1 targets PC mouse and keyboard.
- **Cockpit view.** v1 has a third-person chase camera.

## 4. Anti-goals

Any of these would make the game a failure even if it technically works:

- **Arcade flight.** A jet that turns on a dime, never loses speed, or ignores AoA and stall misses the whole point.
- **Unfair or cheatable leaderboards.** Times the server can't trust, or that come from exploits, make the competition pointless.
- **Laggy or jittery jets.** The local jet must feel instant, and other players' jets must look smooth, not rubber-banding.
- **Unexplained crashes.** Collisions must be reliable. You never pass through a canyon wall at 300+ studs/s, and you never die to something you didn't hit.

## 5. Constraints

- **Platform:** Roblox. Code is Luau, with the client/server split enforced by the engine.
- **Scale (owner decision): 1 stud = 1 m.** Speeds stay fully realistic (the sim runs in meters), and the stud scale only affects rendering. 1:1 keeps courses inside Roblox's practical terrain size (~16k × 16k studs) and place size limit (100 MB). Terrain voxels are 4 m, which is acceptable because **gameplay takes priority over environment looks** (owner decision). Toolbox assets must be scaled up about 3.5×.
- **Speeds:** modern jets at low altitude cruise around 250–350 m/s, which is 250–350 studs/s. Roblox's physics solver isn't built for this, which is why we use our own simulation (§6).
- **Map scale:** at these speeds a 2–3 minute run covers roughly 40–60 km of path. Courses must wind back and forth so they fit within about a 16k × 16k stud area centred on the origin. Precision is no concern at that size.
- **Networking:** Roblox remotes have bandwidth and rate limits. State replication must be compact and rate-limited.
- **Persistence:** DataStores have request budgets and can fail, so writes need retries and must not happen every frame.

## 6. Approaches considered

### 6.1 Tooling
| Option | Trade-off | Chosen? |
|---|---|---|
| **Rojo + VS Code** (luau-lsp, StyLua, Selene, git) | More setup, but a proper editor, types, linting and version control. Studio is used for maps and testing. | ✅ Chosen by owner |
| Studio-only scripting | No setup, but a weak editor and poor version control | ✗ |

### 6.2 Flight simulation
| Option | Trade-off | Chosen? |
|---|---|---|
| **Custom 6DOF simulation on an anchored model** with fixed-timestep integration and shapecast collisions | Full control of the flight feel, deterministic (enables server checks and ghosts), but we write collision detection ourselves | ✅ Chosen by owner |
| Roblox physics (unanchored, `VectorForce` / torque) | Collisions come free, but it tunnels and jitters at 300+ studs/s and fights a realistic feel | ✗ |

### 6.3 Controls
| Option | Chosen? |
|---|---|
| **Mouse aim (instructor) over realistic physics** | ✅ v1 |
| Full manual (Simulator-style) | Later, behind the same input interface |
| Both from day one | ✗ (about 1.5× the flight-control work up front) |

### 6.4 Race mode
| Option | Chosen? |
|---|---|
| **Solo time trials, others visible** | ✅ v1 |
| Live head-to-head | Later |

## 7. Decisions (what the owner decided, as decided)

- Genre: fighter jet **time trials**, fastest time per map, **low-altitude** courses.
- Flight feel: **War Thunder-like**, with heavy emphasis on realistic physics.
- Controls: **mouse aim** first. **Manual later**, so the architecture must allow it.
- Mode: **solo time trials** with other players **visible** in the lobby. **Live racing later.**
- Jets: **modern** (afterburner, transonic and supersonic regime).
- Tooling: **Rojo + VS Code**.
- Simulation: **custom 6DOF simulation**, not Roblox physics.
- Limits: **Shift overrides** the fly-by-wire G/AoA limits. The cost of over-G is a **pilot effect** (blackout/redout), **not airframe damage**.
- Code: **no comments in code**.
- Scale: **1 stud = 1 m**. **Gameplay over environment looks.**
- Roles: **Claude writes most of the code. The owner playtests and makes the decisions.** The plan is ordered as engineering milestones, and each milestone ends with a concrete playtest checklist for the owner.

## 8. Architecture

### 8.1 Project layout (Rojo)
```
roblox-jet-game/
  default.project.json
  src/
    shared/            -> ReplicatedStorage.Shared
      FlightModel/     pure simulation: state + inputs + dt -> new state (no Roblox Instances)
      Aircraft/        per-jet config data (F16.luau): mass, inertia, aero tables, engine
      Atmosphere.luau  ISA density/speed of sound vs altitude
      Net/             remote definitions, packet encode/decode
      Types.luau
    client/            -> StarterPlayerScripts
      JetController    runs local sim at fixed timestep, owns local jet model
      Input/           MouseAimInstructor (v1), ManualInput (later), both produce StickInputs
      Camera/          chase camera, mouse-aim reticle
      Collision        shapecast along each step's travel
      RemoteJets       interpolates other players' jets
      UI/              HUD (speed, Mach, G, AoA, alt, throttle/AB, timer, splits), menus, leaderboard
    server/            -> ServerScriptService
      RunService       start/finish runs, checkpoint validation, timing
      Replication      receives state, sanity-checks, relays to others
      Leaderboards     DataStore / OrderedDataStore
```

### 8.2 Flight model (shared, pure)
> **Superseded in part:** the "No airframe damage" and "Pilot G model" bullets below (and the pilot-effect wording in §1 and §6) were replaced by airframe damage. See [2026-12-08-airframe-damage-design.md](2026-12-08-airframe-damage-design.md) and the M1.1 section of `docs/decisions/m1-rulings.md`.

- **State:** position, orientation (quaternion or CFrame), linear velocity, angular velocity (body frame), throttle/engine spool, fuel is ignored (see below).
- **Inputs (`StickInputs`):** pitch, roll, yaw ∈ [-1, 1], throttle ∈ [0, 1] with an afterburner detent near the top (for example above 0.9). Both the instructor and the future manual input produce exactly this.
- **Integration:** fixed timestep (proposed **1/240 s**, sub-stepped from the render loop with an accumulator). Semi-implicit Euler or RK2/RK4 is the builder's call; stability at high pitch rates matters.
- **Forces and moments:**
  - Lift: `CL(α, Mach)` table with a realistic stall break and post-stall behavior. Side force from `CY(β)`.
  - Drag: `CD0(Mach)` with a **transonic drag rise** near Mach 0.9–1.1, plus induced drag `k·CL²`.
  - Thrust: military and afterburner, varying with Mach and density. Engine spool lag.
  - Control moments from surface deflections, with **damping derivatives** (pitch, roll and yaw rate damping) and static stability (`Cmα`, `Cnβ`).
  - Gravity.
  - **Air density** from altitude (ISA). It matters little at low altitude, but keep it.
- **Fly-by-wire limits (F-16-realistic):** G limiter around +9 / −3 g and an AoA limiter around 25°. These shape how the jet feels and stop the instructor from stalling it casually, while hard maneuvers still bleed energy heavily.
- **Limiter override: superseded (owner decision, 2026-12-09).** Space is now an airbrake, which adds drag and raises the caps to +20 G and 35°. The direct-control override is gone. The normal limits are now +12 / −4 G and 28° AoA. See `2026-12-09-tight-turning-airbrake-design.md`.
- **No airframe damage (owner decision).** Over-G costs the pilot, not the jet.
- **Pilot G model (owner decision: the cost of over-G is a pilot effect):** a G-tolerance model with onset over time. Sustained high positive G builds into greyout, then tunnel vision, then blackout. Sustained negative G builds into redout. Recovery happens over time once G is relieved.
  - *Builder's call, owner to check:* at full blackout (G-LOC) the pilot **loses control**. Stick inputs go to neutral and throttle holds until consciousness returns after a short recovery period. At 300 m/s, low down, that usually means a crash, which makes abusing Shift a real gamble. Below full blackout the effects are visual only.
  - The G-tolerance state lives in the shared simulation, not just the screen effect, so it stays deterministic and can be re-simulated on the server.
- **Fuel:** ignored in v1 (unlimited), because runs are short.
- **Determinism:** the same inputs and the same starting state give the same result on any machine (within float tolerance). No `math.random` or frame-time dependence inside the sim.

### 8.3 Mouse-aim instructor (client)
- The player moves an aim direction with the mouse (camera-relative, War Thunder style), shown as a reticle. The jet's current nose direction is shown as a second marker.
- Each step, a controller (PD or similar) works out `StickInputs` that turn the nose toward the aim point. It rolls into the turn and pulls, the way War Thunder's instructor does, and respects the FBW limits.
- **Owner decision (2026-12-10):** when the aim is mostly below the nose, within 40° either side of straight down as seen along the nose, the instructor pushes the nose down instead of rolling inverted and pulling. It rolls only to bring the belly toward the aim. Aims more to the side than below still roll into the turn and pull. This applies in chase and cockpit view.
- **Owner decision (2026-12-11), revises the one above:** the push applies only while the aim is within 20° of the nose. Beyond 20° inside the band, the instructor rolls over and pulls. It keeps doing that until the aim is within 8° of the nose, then levels out. See `2026-12-11-dive-roll-over-design.md`.
- It sits behind an interface so `ManualInput` can replace it later.

### 8.4 Collision
- The jet is **anchored**, so Roblox physics never moves it.
- Each sim step, **shapecast** (a sphere or block roughly the size of the jet) from the old position to the new position against map geometry (Terrain + parts), with a collision group that excludes other jets.
- On a hit: **crash**. Show a crash effect, the run is invalid, and the player respawns at the start. *(The builder decides whether a "restart from last checkpoint" practice option exists; see §9.)*
- **There are no jet-to-jet collisions** in v1. Other jets are visual only.

### 8.5 Runs and timing (server-authoritative)
- The map defines an ordered list of **gates** (parts tagged with CollectionService, each with an index attribute), plus a start and a finish.
- The player picks a map and the server spawns them at the start with an initial speed (an "air start" at a set speed). The timer starts when they cross the start gate.
- The client reports gate crossings with its sim-time timestamps. **The server checks** that:
  - gates are crossed in order;
  - the replicated state stream is continuous and plausible: speed under the jet's physical maximum, and no teleports between consecutive states;
  - the reported crossing matches a replicated position near the gate;
  - the total time is consistent with server wall-clock time (within latency tolerance).
- If the checks pass, the official time is the **client sim-time** difference between start and finish crossings (fair to high-ping players), as long as it's within tolerance of server wall-clock. Otherwise the run is rejected.
- **Splits** are shown at each gate against the player's personal best.

### 8.6 Replication (others visible)
- The client sends compact state (position, orientation, velocity, throttle/AB flag, sim time) at about **20 Hz** over an `UnreliableRemoteEvent`.
- The server sanity-checks it (§8.5) and relays it to other clients.
- Other clients **buffer about 100–150 ms and interpolate** (Hermite with velocity), falling back to extrapolation for short gaps. Each remote jet is a local anchored model.

### 8.7 Persistence
- **Personal best per map per player:** a DataStore keyed by user ID. It's written only when a new PB is validated, with retries.
- **Global leaderboard per map:** `OrderedDataStore` (time in integer milliseconds, ascending). The top N (for example 50) are read periodically and cached on the server.

### 8.8 Camera and HUD
- A third-person **chase camera** with smoothing and slight lag that conveys speed and G. Mouse moves the aim direction, not the camera directly (War Thunder style).
- HUD: airspeed (km/h, switchable to knots), Mach, G, AoA, altitude above ground (radar altitude matters for low flying), throttle/afterburner, run timer, split delta, next-gate indicator.

### 8.9 v1 map
- One **canyon/valley** course built with Roblox Terrain, sized for the jet's turn radius at 250–350 m/s. Gates are large rings, and their spacing and placement reward low, aggressive flying.
- A low-altitude incentive is open (see §9).

## 8.10 Code conventions (owner decision)

- **No comments in code.** Readability comes from naming, small functions, types and named constants. Explanations go in conversation or in docs, never in source.
- All project coding rules live in `CLAUDE.md` at the repo root and apply to every session.

## 8.11 Calls made after review (builder's calls, owner to check)

- **Anti-cheat depth:** v1 uses the plausibility checks in §8.5. In addition, every run that sets a PB or a leaderboard time **uploads its full input log** (StickInputs per sim step, delta-compressed). The server stores it, so **server-side re-simulation** can be switched on later without any client changes. The flight model must therefore stay deterministic and run on the server (it's pure Luau in `shared/`). Determinism gets unit tests from day one.
- **Ghost recording:** the same stored input logs (plus a downsampled state track) become the ghost data later. Storage: one DataStore key per leaderboard run, kept within the 4 MB limit. Only the top N runs per board and each player's PB are kept.
- **Leaderboard keys:** boards are keyed by **map ID + jet ID + flight-model version**. Every run record stores all three. When the aero tuning changes in a way that affects times, the version is bumped and old boards are kept as "legacy".
- **Places:** **one Roblox place** for v1 and the near future. A small hub area holds a map-selection board, and selecting a map teleports you to that map's region in the same place. Each map lives in its own far-apart region, or one map is loaded at a time if precision demands it. Visible remote jets are filtered to players on the same map. Multi-place teleporting is reconsidered only if maps outgrow one place.
- **Missed gate:** the run continues, and the player must turn back and fly through the missed gate before the next one counts. A "next gate" arrow guides them. A clean restart is always one key away (R).

## 9. Left to the builder

The builder can decide these without changing what gets built. They're marked here so the owner can review them:

- Exact aero coefficients and tables for the F-16, tuned from public data and then by feel.
- Integrator choice and the exact timestep (1/240 s proposed).
- Controller gains for the mouse-aim instructor.
- HUD layout and visual style. Placeholder jet model until a proper one is made or sourced.
- Map layout details: length, number of gates, scenery.
- Whether a "practice: respawn at last checkpoint" option exists (it never counts for the leaderboard).
- How strongly to reward low flying in the course design (tight gates in canyons versus explicit altitude ceilings).
- Testing approach: the pure flight model should get unit tests (e.g. with a Luau test runner run via Lune or in Studio). Gameplay is tested by playtesting.
