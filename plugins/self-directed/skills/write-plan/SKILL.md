---
name: write-plan
description: Use when work spans several files, steps or packages, before building, so a plan exists first. Not for a single small change.
---

# Write a plan

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "writing-plans", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

A plan says what to build, so that a worker who has not seen the code can build it. It holds decisions the worker cannot make alone: which files, which names and signatures, which values the spec fixes, which tests prove it. It holds no status. Where we are lives in `HANDOFF.md`.

Use `plan-template.md` (in this directory) as the one source of the plan's fields. The `orchestrate` skill's "Plan" step points here.

## At each effort level

| Level | What to write |
|---|---|
| Spike | No plan. Do the work. |
| Prototype | A short plan in the reply, not a file: the template's fields in a few lines, one or two packages. |
| Solid | A full plan file from the template. Parallel packages with owned files. One independent review before building, covering the design and the plan together (manual section 1a); a Solid run gets one review, not two. |
| Autonomous | A full plan file, interfaces first, reviewed by an independent agent before building (manual section 5). |

If the owner has not stated a level and the ask is large, ask once (manual section 1a) before planning. Always name the level in the plan.

## How to write it

1. **Ground first.** Read the profile, the spec or the `brainstorm` result, and the code the work touches. Enumerate what exists before deciding anything.
2. **Map files before tasks.** List every file to create or change and what each is responsible for. Give each file one owner; no file belongs to two packages in the same wave. Follow the codebase's patterns; split by responsibility, not by layer.
3. **Cut packages.** A package is a unit one worker can build and test alone, with its own owned files. Fold setup, config and docs into the package whose result needs them. Split only where a reviewer could reject one package and approve its neighbour.
4. **Fix the interfaces.** For each package, write what it consumes and what it provides, with exact names, signatures and types. A worker sees only its own brief, so this is how it learns its neighbours' names.
5. **Fill in the rest** of the template: acceptance criteria, dependencies and waves, the critical path, Leftover id ranges, the live-test plan with its rubric.
6. **Self-review** (below). Fix gaps inline.

## What a step or criterion contains

Enough that a worker can write exactly one reasonable thing, and no more.
- Steps: cut each package's work into steps of one action: write the failing test, run it to see it fail, implement, run it to see it pass, commit.
- A test: its name and its assertions, with the spec's exact values. Tests are written first and must fail through their assertion (manual section 4).
- Code: the file, the exact signature, and any values the spec pins. The worker writes the body. Give a body only for an algorithm the signature and tests do not decide.
- A check: the command to run and the output that means pass.

No placeholders. "TBD", "handle edge cases", "add validation", "write tests for the above", or a type no package defines decide nothing. The opposite failure is a plan longer than the code it describes: that is the code, not a plan.

## Self-review

Run this yourself. At Autonomous it comes in addition to the independent review of the plan, not instead of it. At Solid the one review covers design and plan together.
1. **Coverage:** every requirement in the spec points to a package or criterion. List gaps.
2. **Placeholders and transcripts:** no line that decides nothing; no body the signature and tests already determine.
3. **Consistency:** names and types match across packages (a function called `clearLayers()` in one and `clearFullLayers()` in another is a bug).
4. **Ownership:** no overlapping owned files within a wave; every file in the map has an owner.
5. **Proportion:** a plan several times longer than its spec is a transcript. Cut bodies down to signatures and assertions.
6. **Review focus:** each failure mode listed has a test in the owning package; an empty section means you checked.

## Handoff and execution

Send the plan to the owner before launching (the `orchestrate` skill's "Plan" step). Record any defaults you chose in the decision log; ask only what manual section 1 allows.

**Executing the plan.** At Prototype, hand the plan to one worker (manual section 1a: Prototype uses 1-2 workers); the lead stays a manager. At Solid and above, hand it to `orchestrate`: workers build the packages (manual section 9). From Solid, invoke the `test-first` skill (Skill tool) before any package is dispatched, so each brief carries its loop. The worker writes each test first and quotes counts from the real run, and keeps progress in `HANDOFF.md` if the work spans sessions. Decide conflicts and gaps yourself and note the decision; stop only for what manual section 1 says to ask about.
