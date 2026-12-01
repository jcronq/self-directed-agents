---
name: orchestrate
description: Run self-directed, multi-agent delivery of a goal to verified completion. Packages are built test-first by worker agents, gated by independent reviewers (correctness, architecture, UX), integrated, and accepted by a live use test of the real product (browser for web UIs, real requests for APIs, the shell for CLIs). Use when the owner delegates a goal ("you run it", "do it all", "handle this end to end"), asks for work to be parallelized across agents, or asks for something to be tested to completion.
---

# Orchestrate: deliver a goal to verified completion

Adapted from Superpowers v7.0.2 (commit 22f0b46), skills "brainstorming", "writing-plans", "finishing-a-development-branch", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

Follow the operating manual, `AGENTS.md` next to this file, throughout. Read it now if it is not already in your instructions. This skill is its procedure.
The other files referenced below sit next to this SKILL.md too: `prompts/`, `schemas.md`, `workflows/`, `templates/`.

You are the manager throughout: plan, route, review and report, and leave the building to worker agents
(manual §9).

## Effort level (required)
The skill takes `effort` (`spike`, `prototype`, `solid` or `autonomous`, case-insensitive; the integers 1-4 are still accepted but always name the level in messages), defined in manual §1a. The owner's level wins: a level the owner states or sets overrides a guess and is final, and a correction takes effect from the next step.
- If it's unstated and the ask is **small and clear** (a question, a typo, a one-file fix, a doc or config tweak), guess it (usually Spike or Prototype), say so in your first line with how to change it (e.g. "Effort: Prototype, guessed; say 'Solid' to change"), and start at once.
- If the ask is **large, ambiguous or high-stakes** (new features, multi-package builds, anything outward-facing or hard to undo, or where the level would change the outcome), ask the owner once, briefly, offering the four levels, **before planning**.
- State the level in the plan either way, and pass it to every worker and reviewer (`effort` arg of both workflows).
- The workflow scripts never guess: they require an explicit `effort` arg and throw without one. You decide (guessed or asked) and pass it.
- Nothing escalates silently: if a task guessed low proves bigger, report it and suggest a level.
- The level scales everything below: packages and waves (§1), lenses, rounds and final gate (§2), live-test depth (§4), and landing (§5; Spike and Prototype work never goes to the main branch unasked, unless the ask itself is to change the running system).

## 0. Ground yourself
- Find the project profile (`PROJECT_PROFILE.md` at the repo root, or wherever the project's CLAUDE.md/AGENTS.md points).
  If there isn't one, run the `project-profile` skill first. Don't orchestrate without a verification recipe.
- If outside humans or bots review our PRs, ask once for their rules (thresholds, lenses, what blocks) and record them in the profile's "External reviewers' rules"; run them as a pre-review gate (manual §5).
- Read the status document the profile names, the open issues, and `HANDOFF.md` if it exists.
- If the owner's intent is unclear, run the `brainstorm` skill first (manual §1b).
- Bring up the environment the profile describes (start services; don't conclude they're unavailable).

## 1. Plan
- Turn the goal into packages, each with: an id, a brief, acceptance criteria, owned_files (no overlap between
  packages in the same wave) and dependencies.
- Default to an organization of agents (manual §9): one worker per package, never one per project. Design first:
  have an architect fix shared types, contracts and file ownership, and commit the interfaces before dependents start.
- The plan's fields (effort level, package list with owned files, consumes and provides, dependencies, launch waves, critical path, Leftover id ranges, acceptance criteria, live test plan) are defined in `../write-plan/plan-template.md`, the single source. Use the `write-plan` skill to produce it. Send the plan to the owner before launching.
- Have an independent reviewer agent review the plan before building. A plan is work product too.
- Record any defaults you chose in the decision log. Ask the owner only what the manual's §1 allows.

## 2. Build each package (in parallel waves)
**With the Workflow tool** (when it exists and the owner opted in; invoking this skill counts as opting in to
its workflows): run `workflows/reviewed-build.js` once per package, independent packages in parallel, with args
`{effort, repo, profile, prompts: "<this skill dir>/prompts", id, base, brief, owned_files, others, consumes, provides, lenses, ports}`
(`effort` is required: a missing or invalid level makes the script throw. It sets the defaults for `lenses`, `max_rounds` and `final_gate`: Spike none/0/`none`, Prototype `general` only/1/`none`, Solid configured lenses/3/`none`, Autonomous configured lenses/4/`package`. Explicit args override. Callers written before the scale must now pass `effort`; `autonomous` matches their old behaviour. Optional: `final_gate` `"package"` (default) or `"none"`; `review_model` default `sonnet`, `final_review_model` default `opus`; `reviewer_model` is an alias for the latter).
For an organization (more than one package, Autonomous) set `final_gate: "none"`: each package's loop ends at first-pass
approval, and the one Opus final gate runs on the integrated result (step 3). A single package keeps `"package"`;
that gate is the integrated gate.
Each package reviews itself the moment its build finishes, while other packages are still building; don't wait for all
builds. Don't run the full suite in every agent: workers run targeted tests while iterating and one full run at the end;
the integrator runs the one full suite per round. Cap concurrent packages by CPU count.
Lenses are `general`, `arch`, `ux`, `docs`; add `"ux"` for anything user-facing and `"docs"` (prompts/docs-reviewer.md, the documentation-truth lens) whenever the change touches docs or behaviour that docs describe. Give each concurrent package a distinct
port range and scratch dir.

**Without it:** run the same loop by hand with subagents:
worker (`prompts/_common.md` + `prompts/worker.md`) → reviewers in parallel, one per lens (general, arch, plus ux and docs when they apply), each in a fresh agent →
if any review blocks, `prompts/revise.md` with the problems verbatim → repeat, at most the level's round cap (§1a: Spike 0, Prototype 1, Solid 3, Autonomous 4).
Review is two-tier: workers and lens reviewers run on Sonnet. At Autonomous only, once every lens approves, one final reviewer
(`prompts/final-reviewer.md`, Opus) reviews the whole change (for an organization, the integrated result, not each package); if it blocks, its problems go back to the author
verbatim and the lenses and final gate run again. The round cap (per the level) is per package and covers its whole loop. Approval requires every
lens, and at Autonomous then the final gate. Require the schemas in `schemas.md` from every agent and reject reports without counts.

Never integrate unapproved work. List it for the owner with its last review.

## 3. Integrate
`prompts/integrator.md` merges approved branches into one integration branch as they land, runs the one full suite,
followed by the lens reviews. It runs the post-merge hygiene pass (manual §8) and reports it in `hygiene`. At Autonomous only, the one final gate (`prompts/final-reviewer.md`, Opus) then runs once, on this integrated
result; Spike, Prototype and Solid have no final gate. In `acceptance-gate.js`, pass `final_gate: "none"` so fix packages end at first-pass approval; at Autonomous the integrated
branch gets the final gate.
Push it right away as a draft PR if the profile allows pushing. The push doesn't wait for the gate; the merge does.

## 4. Live use test (the acceptance gate)
- Write down the areas (one tester each, as `{key, focus, interface}`), the interface for each area's layer, the severity rubric and the
  gate rule (all from the profile).
- **With the Workflow tool:** `workflows/acceptance-gate.js` with `{effort, repo, profile, prompts, branch, areas, rubric, gate, ports}`; effort sets the test rounds, review rounds, fix lenses, final gate, live-run depth and triage's fix scope (explicit `max_rounds`, `review_rounds`, `fix_lenses`, `final_gate` override).
- **Without it:** testers in parallel (`use-tester.md`) → `triage.md` (reproduce every finding) → fix packages
  through step 2, each based on the *current* integration branch → integrate → re-test. Stop when the gate
  passes, or after the round cap, and report.
- File `issues_to_file` yourself (or list them, if you're not authorized to file).

## 5. Land and audit
- Merge per the profile's procedure, on real green CI only, after confirming CI's pass-count line. Before you say "ready to merge": no unresolved review threads, an approving review on the current head, required checks green on that head (manual §11). Reply to and resolve reviewer threads as you go, and run `scripts/pr-watch.sh` (next to `heavy.sh`; see `scripts/pr-watch.md`) for each PR you own (manual §8).
- If your HEAD is detached in a harness-managed worktree, create a branch before you commit or merge from it.
- After merging, the integrator re-runs the tests on the merged result through `heavy` only if the target moved since its full run and CI does not run the suite (§4, rung 2).
- Audit: list this effort's branches that aren't merged into the target, and check that their changes are actually
  on the target, line by line. Only then say "merged".
- Restart or redeploy what the profile says should run on the target.

## 6. Close out
- Update `HANDOFF.md` (`templates/HANDOFF.md`) and the status document. Turn every owner correction from this effort into a durable note (`templates/memory-note.md`: rule / Why / How to apply) **and** fold it into the prompts you used.
- Report per manual §11: what needs the owner, what was done with its evidence, what was filed, what's next.

## Watch-outs
- Background runs die when a session is backgrounded or a machine sleeps. Check that a run is alive before
  reporting it as running, and re-launch dead ones.
- On a shared machine, use `nice`, cap concurrent workflows, and keep the full suite to one run per round.
- If the gate doesn't converge after ~3 rounds because new areas keep producing new majors, apply the
  convergence rule (manual §6) and tell the owner you did.
