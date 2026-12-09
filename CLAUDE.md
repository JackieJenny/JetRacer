# Project rules: Roblox Jet Time Trials

These rules bind every session that touches this repo. They override convenience. If a rule blocks the work, stop and say so. Never quietly work around a rule.

## Source of truth

- The approved design lives in `docs/superpowers/specs/`. Read the relevant spec section before changing code it covers.
- The approved plan lives in `docs/superpowers/plans/`. Work the plan in order. Do not skip ahead or merge tasks without saying so.
- **Never change a requirement on your own.** If a requirement looks wrong, too hard or impossible, stop and raise it with the owner. Building something easier and calling it done is the worst outcome in this project.
- Decisions the owner made (marked "owner decision" in the spec) are fixed. Calls marked "builder's call" can change, but say so when you change one.

## No cheating on requirements

- No stubs, placeholders, `TODO`s, fake data or hardcoded return values presented as finished work. If something is partial, say exactly what is missing.
- Never fake physics. Flight behavior must come from the forces and moments in the flight model. No scripted shortcuts that clamp speed, snap orientation, cancel energy loss or "assist" the jet outside the defined instructor and fly-by-wire logic.
- Never weaken a test to make it pass. Never special-case code to satisfy a test. Never delete or skip a failing test without the owner's approval.
- Never claim something works without running it. "Done" means the verification below has passed and its output has been seen.
- Never widen scope silently either. Features listed as non-goals for v1 are not built until the owner asks.
- Report honestly: what was done, what was verified and how, what wasn't verified, and any deviation from the spec.

## Code style

- **No comments in code.** Not inline, not block, not doc comments, not commented-out code. Make the code explain itself:
  - descriptive names for variables, functions, modules and constants, with units in the name where relevant (`airspeedMetersPerSecond`, `maxPositiveLoadFactor`);
  - small functions that do one thing;
  - named constants and config tables instead of magic numbers;
  - Luau types on every module boundary.
- Every file starts with `--!strict`. The `--!strict` directive is the only permitted `--` line.
- Formatting comes from StyLua and linting from Selene. Fix lint warnings; don't suppress them.
- Module layout follows spec §8.1. `src/shared/FlightModel` stays pure: no Instances, no services, no `task`, no `math.random`, no wall-clock time. Same inputs, same outputs.
- Client/server boundary: never trust the client. Anything that affects a recorded time is validated on the server.
- Units: SI inside the flight model (meters, seconds, kilograms, radians). Convert to studs only at the boundary, with the shared conversion helpers.
- No dead code, unused parameters or speculative abstractions. The one deliberate abstraction is the `StickInputs` input interface (spec §8.3).

## What to test (owner decision)

- Don't write a test for every function. Write tests only for behaviour that would be costly if it broke silently, or that a lot of other code depends on:
  - the flight model and its envelope numbers (the feel anchors);
  - determinism and input sanitising (the anti-cheat boundary);
  - game rules with exact numbers the owner tuned (damage, repair, thresholds);
  - fiddly maths where a sign or unit slip is easy (quaternions, frames, interpolation).
- Skip tests for simple glue, UI layout, formatting one-liners and code that only wires modules together. For those, the playtest checklist is the check.
- This doesn't loosen the rule above. Existing tests stay unless the code they cover is removed or changed by an owner decision.

## Verification before claiming done

Run all of these and read the output before saying a task is complete:

1. `stylua --check src` passes.
2. `selene src` passes with no warnings.
3. Unit tests pass, including the flight-model determinism tests.
4. `rojo build` succeeds.
5. For gameplay changes, state what needs a playtest in Studio and what to look for. Don't claim it feels right if it hasn't been flown.

## Working with the owner

- Claude writes most of the code. The owner playtests and makes the decisions.
- Every milestone ends with a playtest checklist: what to fly, what to look for and what "right" feels like, so the owner can judge it in Studio.
- The owner is an experienced programmer who is new to Roblox and Luau. Explanations of Roblox patterns go in the conversation, not in code.
- Ask when a choice changes what gets built. Make and state small calls yourself.

## Running under herdr

The owner runs agents for this repo in herdr (a terminal multiplexer for coding agents). When a session is inside a herdr pane, `hc` is available for coordinating other agents. Run `hc --skill` once for the full manual.

- Parallel work goes through `hc`, one helper per independent task: `hc run --json --cwd <repo or worktree> -- claude` starts a helper as a sub-agent of this session, `hc send <address> "<task>"` gives it work, `hc wait <address>` waits until it is idle or blocked, and `hc read <address> --lines 50` reads its output.
- Helpers that edit code at the same time each get their own git worktree so they don't overwrite each other's files.
- Every helper follows these project rules. Include "Follow CLAUDE.md" in every task sent to a helper, and verify a helper's work with the checks under "Verification before claiming done" before reporting it as done.
- Don't start helpers for work that has to happen in order, such as consecutive plan tasks that depend on each other.
