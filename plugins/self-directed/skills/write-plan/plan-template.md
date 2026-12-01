# Plan: <goal in one line>

Copy this file, fill every field, and send it to the owner before launching. A plan says what to build; it holds no status (that goes in `HANDOFF.md`). This file is the one source of the plan's fields; `orchestrate` points here.

## Effort level

Spike, Prototype, Solid or Autonomous (name it, never a number). Say whether the owner set it or you guessed it.

## Goal and spec

One sentence of goal. Path of the spec or design this plan implements. Project-wide constraints copied verbatim from the spec, one per line.

## File map

Every file to create or change, with its one responsibility and its owning package.

## Package list

One block per package:

- **id:** short name (for example `A`).
- **brief:** what the worker builds, self-contained.
- **owned_files:** the exact files only this package edits. No overlap with another package in the same wave.
- **consumes:** the interfaces it uses from other packages (exact names, signatures, types).
- **provides:** the interfaces others rely on (exact names, signatures, types).
- **acceptance criteria:** checkable statements, each with the command and the output that means pass.
- **steps (optional):** the work cut into one-action steps: write the failing test, run it to see it fail, implement, run it to see it pass, commit.
- **dependencies:** the package ids it waits for, and whether it waits for the interface commit or the finished package.
- **Leftover id range:** ids reserved for this package's leftovers (for example `L1-L9`), so parallel workers never collide.

## Dependencies and parallel launch waves

Which packages launch together. A dependent package launches once its dependency's interface commit lands.

| Wave | Packages | Starts when |
|---|---|---|

## Critical path

The chain of packages that sets the finish time. Put the longest chain first and split it if it dominates.

## Live-test plan

How the finished product is used through its real interface (manual section 6): the interface, the scenarios, and the severity rubric written before the run.

| Severity | Meaning for this product |
|---|---|
| blocker | |
| major | |
| minor | |
| out of scope | |

## Review focus

The inputs or failure modes the spec implies but no acceptance criterion exercises, most likely first. Each gets a test in the package that owns the code.

## Defaults chosen

One line each: the default, and why.

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "writing-plans", by Jesse Vincent, MIT; see THIRD_PARTY_NOTICES.md in the self-directed-agents kit.
