# Golden-hour sun Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Put a 12° golden-hour sun dead ahead of the air start, with god rays.

**Architecture:** Three property changes on the `Lighting` node of `default.project.json`. No code.

**Tech Stack:** Rojo 7.7.1 project file, Lune for checking the built place.

**Spec:** `docs/superpowers/specs/2026-12-09-golden-hour-sun-design.md`

## Global Constraints

- `TimeOfDay` = `"12:00:00"`, `GeographicLatitude` = `-54.5`, `Sky.CelestialBodiesShown` = `true`.
- Nothing else in `Lighting` changes. `SunRays` stays at Intensity 0.204, Spread 1.

## Review Focus

- Wrong sign on the latitude puts the sun behind the spawn. The playtest step `GetSunDirection()` is the only check: Lune cannot compute the engine's sun.
- Rojo silently dropping a property. Covered by reading the built place back.

---

### Task 1: Golden-hour sun

**Files:**
- Modify: `default.project.json` (the `Lighting` node)

- [ ] **Step 1:** Set the three values from Global Constraints.
- [ ] **Step 2:** `rojo build -o build/m1.rbxl`, then read `build/m1.rbxl` with Lune. Expected: `TimeOfDay 12:00:00`, `GeographicLatitude -54.5`, `CelestialBodiesShown true`, and every other `Lighting` property unchanged from before (diff of the property dump shows only those three lines).
- [ ] **Step 3:** `stylua --check src`, `selene src` (0 warnings), `lune run tests/run` (all pass).
- [ ] **Step 4:** Commit the spec, plan and `default.project.json`: `feat(course): golden-hour sun ahead of the air start`.
