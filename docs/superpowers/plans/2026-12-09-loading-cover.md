# Loading screen and reset cover Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The player never sees canyon walls drawing in: a loading screen on join and a short cover on every reset, with the camera parked at the start while the renderer draws it.

**Architecture:** One cover module in `ReplicatedFirst`, shown at once by a `ReplicatedFirst` script, and driven by the jet controller. The controller gains a "covered" phase in which the simulation doesn't step.

**Tech Stack:** Luau, Rojo 7.7.1, `TweenService`, `ContentProvider`.

**Spec:** `docs/superpowers/specs/2026-12-09-loading-cover-design.md`

**Start only after** the other session's camera work to `src/client/Jet/JetController.client.luau` is committed. Build on top of it.

## Global Constraints

- Join warm-up 3 s, reset warm-up 1 s, fade in 0.25 s, fade out 0.5 s, as named constants.
- Join text: `Loading canyon…`. Resets: no text.
- The simulation never steps while the cover is up. Aim and throttle are reset when the cover lifts.
- No comments, `--!strict`, Luau types on module boundaries (CLAUDE.md).
- No unit tests (UI and wiring). The playtest in the spec checks it.

## Review Focus

- R pressed again while a reset cover is already running: must not start a second sequence.
- A crash timer running out during a cover started by R: must not start a second sequence.
- Rojo's default loading screen gone but our cover not yet parented: must not flash the map. The ReplicatedFirst script must parent the cover before calling `RemoveDefaultLoadingScreen`.
- Yielding inside a `BindToRenderStep` callback: the sequences run in `task.spawn`, never inline.
- HUD visible above the cover: the cover's `DisplayOrder` is above the HUD's.

---

### Task 1: Cover module and first-frame script

**Files:**
- Create: `src/first/LoadingCover.luau`, `src/first/ShowLoadingCover.client.luau`
- Modify: `default.project.json` (add `"ReplicatedFirst": { "$className": "ReplicatedFirst", "$path": "src/first" }`)

**Interfaces:**
- Produces, in `LoadingCover`:
  - `LoadingCover.show(message: string)`: creates the cover once (ScreenGui `LoadingCover`, `IgnoreGuiInset`, `ResetOnSpawn = false`, `DisplayOrder` above the HUD's), parents it to the local player's `PlayerGui`, sets the text, and makes it fully opaque at once.
  - `LoadingCover.fadeIn(seconds: number, message: string)` and `LoadingCover.fadeOut(seconds: number)`: tween the opacity and yield until done.
- `ShowLoadingCover.client.luau`: `LoadingCover.show("Loading canyon…")`, then `ReplicatedFirst:RemoveDefaultLoadingScreen()`.

- [ ] **Step 1:** Write both files and the project mapping.
- [ ] **Step 2:** `rojo build -o build/m1.rbxl`, then read it with Lune. Expected: `ReplicatedFirst` holds a `ModuleScript LoadingCover` and a `LocalScript ShowLoadingCover`.
- [ ] **Step 3:** `stylua --check src`, `selene src` (0 warnings).
- [ ] **Step 4:** Commit `feat(ui): loading cover shown from the first frame`.

### Task 2: Covered phases in the jet controller

**Files:**
- Modify: `src/client/Jet/JetController.client.luau`
- Modify: `src/client/Input/InputReader.luau` (reset also clears a pending restart)

**Interfaces:**
- Consumes: `LoadingCover` from Task 1, via `ReplicatedFirst:WaitForChild("LoadingCover")`.
- The controller holds `covered: boolean`. While `covered`, `onFlightStep` returns before restart handling, the crash countdown and the simulation. The camera and input steps still run, so the camera parks behind the frozen jet.
- `local function coveredRespawn(fadeInSeconds: number, warmUpSeconds: number, message: string)`: sets `covered`, fades the cover in, calls `respawn()`, waits the warm-up, calls `input:reset` with the start heading (discarding mouse movement made under the cover), fades out, clears `covered`. It is the only respawn path after start-up.
- Join: after the existing waits, `ContentProvider:PreloadAsync({ Lighting })`, then `coveredRespawn(0, JOIN_WARM_UP_SECONDS, "Loading canyon…")` with the cover already opaque from Task 1. Render steps are bound before it, so the camera parks during the warm-up.
- R and the end of the crash display both call `task.spawn(coveredRespawn, FADE_IN_SECONDS, RESET_WARM_UP_SECONDS, "")`.

- [ ] **Step 1:** Make the changes.
- [ ] **Step 2:** `stylua --check src`, `selene src` (0 warnings), `lune run tests/run` (all pass), `rojo build -o build/m1.rbxl`.
- [ ] **Step 3:** Commit `feat(jet): hold the jet under a cover while the start area draws`.
- [ ] **Step 4:** Give the owner the spec's playtest list.
