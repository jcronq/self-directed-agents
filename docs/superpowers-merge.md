# Merging Superpowers into the kit: design

Status: built; live-tested in rounds 1-3 (S90 found and closed); final gate. This document was written before the build; sections 7, 9 and 10 are marked where they are history. Effort level for the whole effort: **Autonomous**.

Source reviewed: Superpowers v7.0.2 (commit 22f0b46, MIT, copyright 2025 Jesse Vincent), read as text only. Nothing from it was run, installed or executed.
Kit base: `main` at 53b9cc8.

Goal, as the owner set it: merge the best of Superpowers into the kit as kit skills, adapted to the kit's rules and effort levels, credited under MIT. One rule set; nothing installed from outside.

Section names below (like "Evidence standard") are headings in `plugins/self-directed/skills/orchestrate/AGENTS.md`, called "the manual" here. The root `AGENTS.md` is a symlink to it.

## 1. Decision summary

Four new kit skills. Everything else is either folded into an existing manual section or prompt, or skipped.

| Superpowers skill | Decision | Reason | Effort levels |
|---|---|---|---|
| brainstorming | **Adopt** as `brainstorm` | The kit has no way to turn a big, vague ask into a design. Adapted so it asks only about the owner's taste, never about technical details. | Not at Spike. Prototype: one short message, at most one question. Solid: options plus a short design doc, one review. Autonomous: the same, plus interfaces first and a design review. |
| writing-plans | **Adopt** as `write-plan` | The kit says "plan" in the manual and `orchestrate` but has no plan format. Adapted to the kit's package, wave and Leftover-id shape. | Not at Spike. Prototype: short plan in the reply. Solid and Autonomous: full plan file. |
| systematic-debugging | **Adopt** as `debug` | The kit has no debugging method. The root-cause-first rule fits the kit's evidence standard. Its three supporting notes are kept as reference files. | All levels. Spike: read the error and reproduce, nothing more. Prototype and up: regression test. |
| test-driven-development | **Adopt** as `test-first` (small); the manual's "Verification ladder" keeps its wording and points to it | The ladder already says "test-first" and the effort table (section 1a) puts full test-first at Solid. The skill adds the red-green-refactor loop and the anti-pattern list, which the manual lacks. | Solid and Autonomous only. Spike: smoke check. Prototype: main-path tests, written first if cheap, from the ladder, with no skill. |
| verification-before-completion | **Merge** into "Evidence standard" and "Definition of done" | Same rule, already there. Only its claim-versus-proof table is new. | All levels. |
| receiving-code-review | **Merge** into `prompts/revise.md` and "Integration hygiene" | The kit has the revise loop and thread discipline. Add "verify before you implement" and "push back with evidence". | Prototype and up (where reviews exist). |
| requesting-code-review | **Merge** (spec-first order) into `prompts/reviewer.md`; skip the rest | The kit's reviewer prompts and lenses already cover it. Only "check the brief first, then quality" is new. | Prototype and up. |
| dispatching-parallel-agents | **Merge** a short "when not to parallelize" bullet into "Running an organization of agents"; skip the rest | The manual's section 9 covers dispatch in more depth. | Solid and Autonomous. |
| subagent-driven-development | **Skip** as a skill; **merge** two ideas ("Rulings" with cost-if-wrong, and the status vocabulary) | Section 9 and the `orchestrate` skill are the kit's version, with stricter review. | Solid and Autonomous. |
| executing-plans | **Skip**; **merge** one paragraph into `write-plan` | It is the single-agent version of the worker prompt. | Prototype. |
| using-git-worktrees | **Merge** into "Environment: no false blockers" and `prompts/_common.md` | Kit rule exists. Add "detect an existing worktree first", the submodule guard and "clean baseline". Drop the consent question. | All levels with a worktree. |
| finishing-a-development-branch | **Skip**; **merge** two checks into the `orchestrate` skill's "Land and audit" | Its discard path deletes branches and worktrees, which the manual's "Authority and decisions" reserves to the owner. | Solid and Autonomous. |
| using-superpowers | **Skip** the bootstrap; replace with a short skill index in the manual | The "check for a skill before any action" rule makes every small ask slow. | n/a |
| writing-skills | **Skip** as a skill; **merge** three points into the README "Improving it" | Maintenance of the kit, used rarely. A full pressure-test method is heavy. | n/a |
| diagnosing-superpowers | **Skip** | It diagnoses Superpowers' own sessions and builds bug reports for its maintainers. | n/a |

## 2. Per-skill analysis

### 2.1 brainstorming

- **What it does.** Before any building, it works out what the person wants and why. It reads the project first, plays the request back, asks one open question about the why, lays out approaches in a message of their own, writes a design doc (short or full, sized to the work), gets approval, then hands to writing-plans. It can offer a visual companion, which is a small local web server in `scripts/`, and a "builder check" subagent. It has an opt-out for a quick task ("everything that matters is in the request") and a "spike" mode.
- **Overlap.** The `orchestrate` skill's "Effort level (required)" and "Plan" sections; the manual's "Effort level" (ask once on large asks) and "Definition of done" (specification, design, reflection checkpoints). The kit says what to do (ask once, plan) but not how to find out what the owner wants.
- **Conflicts.**
  - It asks many questions. The manual's "Authority and decisions" says to decide and ask only about taste, irreversible actions or credentials.
  - Approval gates before the plan clash with an unattended Autonomous run.
  - The visual companion starts a server from bundled scripts. That is untrusted code, a heavy job under the `heavy` cap, and not what the kit uses for visual checks.
  - It says "must use before any creative work", which would fire on small asks.
- **Adaptation.** Keep: look before you ask, play it back, "why" before "what", approaches laid out with a recommendation, size the design to the work. Change: questions limited to the owner's taste, one at a time; at Autonomous the design goes to an independent reviewer instead of waiting on the owner (the owner is asked only where the manual's rules allow); the level question is folded into the first message and does not count toward Prototype's single question. At Autonomous, a taste question the owner cannot answer in time is parked and decided as a `Ruling:` with the cost if wrong. Drop: visual companion, builder check, spike mode (the manual has Spike). The design doc goes where the profile says, else `docs/designs/`.

### 2.2 writing-plans

- **What it does.** Writes an implementation plan for an engineer who has not seen the code: file map, bite-sized tasks, exact interfaces and tests, a header telling workers to use subagent-driven-development, no placeholders, a self-review pass, then a handoff choice.
- **Overlap.** The `orchestrate` skill's "Plan" (package list, owned files, consumes and provides, waves, critical path); the manual's "Running an organization of agents" (interfaces first, plan the critical path); `HANDOFF.md` template.
- **Conflicts.**
  - The header points to Superpowers skills.
  - Checkbox task lists duplicate `HANDOFF.md` as the state record.
  - It plans tasks, where the kit plans packages with owned files and Leftover id ranges.
  - It saves under `docs/superpowers/plans/`.
- **Adaptation.** Keep: file map before tasks, "no placeholders", exact names and tests, self-review, right-sized tasks. Replace the header with the kit's plan fields (effort level, package list, owned files, consumes and provides, waves, critical path, Leftover id ranges, acceptance criteria). Split the roles: the plan file says what to build and is stable; `HANDOFF.md` says where we are. Execute with `orchestrate` at Solid and above, or hand it to one worker at Prototype (the one paragraph merged from executing-plans).

### 2.3 systematic-debugging

- **What it does.** An iron law: no fix without root cause. Four phases: investigate (read errors, reproduce, recent changes, gather evidence across components), find a working pattern to compare, form one hypothesis and test it minimally, then fix with a failing test first. After three failed fixes, question the architecture. Reference notes cover root-cause tracing, defense in depth, condition-based waiting, plus a shell script and a TypeScript example.
- **Overlap.** The manual's "Evidence standard" and "Verification ladder" (baseline, test-first, new test must fail through its assertion). Nothing in the kit covers how to find a cause.
- **Conflicts.**
  - "Use for any issue" would turn an obvious one-line fix into four phases.
  - "After three failures, ask your human partner" conflicts with deciding by default; the kit's answer is to report, name the effort level and suggest a higher one ("Nothing escalates silently"). At Autonomous the item is parked and reported, a level is suggested, and work on the rest continues.
  - `find-polluter.sh` and the `.ts` example are code we would ship and maintain.
- **Adaptation.** Keep: the iron law, phases, the multi-component evidence step, the three-fix stop (at Autonomous: park the item, report it, suggest a level, keep working on the rest). Scale: at Spike do only "read the error, reproduce, fix"; Prototype adds a regression test; Solid and up run all phases with the written root cause in the report. Ship the three reference notes as text. Do not ship the script or the `.ts` example (a prose pointer replaces the polluter script).

### 2.4 test-driven-development

- **What it does.** Red, green, refactor, with the law "no production code without a failing test"; code written first must be deleted. A rationalization table, and a companion file on good tests and anti-patterns (mocks, test-only methods and so on).
- **Overlap.** The manual's "Verification ladder" already says: test-first, a new test must fail through its assertion (not an import error), mutate guards, never weaken tests.
- **Conflicts.**
  - "Always, no exceptions" clashes with the effort levels (Spike has a smoke check, Prototype main-path tests).
  - "Delete the code" is a destructive step; the kit asks first for destructive local actions on things it did not create (here it would be the agent's own code, but the blanket order is too strong at low levels).
  - "Exceptions: ask your human partner" clashes with deciding by default.
- **Adaptation.** Keep: loop, the rationalization table, the anti-pattern list. The skill cites the ladder's wording instead of restating it. It applies from Solid; at Prototype the ladder alone applies (main-path tests, first if cheap). Replace "delete the code" with "set it aside and write the test first, and show the failure at the assertion".

### 2.5 verification-before-completion

- **What it does.** No success claim without fresh evidence: identify the command, run it in full, read the output, then claim. A table of claims against what really proves them, red flags, rationalizations.
- **Overlap.** Direct: "Evidence standard", "Definition of done" items 2, 3 and 6, and `schemas.md` (report counts).
- **Conflicts.** None in substance. Its tone ("Skip any step = lying") is stronger than the kit's.
- **Adaptation.** Merge only the claim-versus-proof table into "Evidence standard" in neutral wording, and reference it from `prompts/_common.md`. No separate skill: the manual is always loaded, a skill would be a second copy.

### 2.6 receiving-code-review

- **What it does.** How to take review feedback: understand it, verify it against the code, no performative agreement ("You're absolutely right"), push back with evidence when wrong, YAGNI check on "professional" suggestions, implementation order, thread replies on GitHub.
- **Overlap.** `prompts/revise.md` (fix the reviewer's problems verbatim); "Integration hygiene" (reply to every comment, resolve threads); the manual's "Independent review" (bounded rounds).
- **Conflicts.** The kit hands problems to the author "verbatim as blocking items". Superpowers lets the author reject a finding. Both can stand if the rejection is itself evidence the reviewer has to answer.
- **Adaptation.** Add to `prompts/revise.md`: verify each problem before changing code; if it is wrong, say so with evidence in the report (a rebuttal, which the next reviewer must answer) instead of a silent skip; no thanks or flattery. Add one bullet to "Integration hygiene" for outside reviewers (clarify before acting, push back with evidence).

### 2.7 requesting-code-review

- **What it does.** When to request a review (after each task, before merge), how to brief the reviewer with a diff range and requirements, and a `code-reviewer` prompt.
- **Overlap.** The whole "Independent review" section and `prompts/reviewer.md`, `architecture-reviewer.md`, `ux-reviewer.md`, `docs-reviewer.md`, `final-reviewer.md`.
- **Conflicts.** One reviewer replaces the lens split; reviews are not tiered.
- **Adaptation.** Skip, except one idea for `prompts/reviewer.md`: check the work against the brief first (does it do what was asked?) and then quality.

### 2.8 dispatching-parallel-agents

- **What it does.** When two or more independent tasks have no shared state, dispatch one agent per problem domain with a focused prompt, constraints and an expected output. Lists "when not to" (related failures, exploratory, shared state).
- **Overlap.** "Running an organization of agents" (one worker per package, owned files, own worktree, port range) and `prompts/worker.md`.
- **Conflicts.** None. It is weaker than the kit's version.
- **Adaptation.** Merge only the "when not to parallelize" list into section 9: shared state, one root cause behind several failures, exploratory work.

### 2.9 subagent-driven-development

- **What it does.** Executes a plan with a fresh implementer per task, a task review (spec then quality), a final broad review, a ledger, "rulings not stalls", continuous execution, model selection by task weight, and a re-review prompt.
- **Overlap.** The manual's "Running an organization of agents", "Independent review", "Authority and decisions"; the `orchestrate` skill and `reviewed-build.js` workflow.
- **Conflicts.**
  - It is the kit's org of agents in another shape, with a different review flow: one review per task, not a lens per package plus an Opus final gate on the integrated result.
  - Model selection by task weight conflicts with the kit's Sonnet workers and Opus final gate.
  - Tasks as the unit, not packages with owned files.
  - It gives the lead the implementer role at times; the kit's lead is a manager.
- **Adaptation.** Skip as a skill. Two merges: in "Authority and decisions", record a default as `Ruling: what, why, cost if wrong` in the decision log; and use its implementer status vocabulary (done, done with concerns, blocked, needs context) as free text in `unresolved` in worker reports, with no change to the schemas.

### 2.10 executing-plans

- **What it does.** The inline version: the same agent executes the plan task by task, with a ledger and a final review.
- **Overlap.** `prompts/worker.md`; the `orchestrate` skill's "Without it" path.
- **Conflicts.** The kit's manager role (section 9) says the lead does not build at Autonomous.
- **Adaptation.** Skip as a skill. One paragraph in `write-plan` says: at Prototype, hand the plan to one worker and the lead stays a manager; at Solid and above, hand it to `orchestrate`.

### 2.11 using-git-worktrees

- **What it does.** Detect if already isolated (the git-dir compare with a submodule guard), prefer the harness's native worktree tool, fall back to `git worktree`, do project setup, verify a clean baseline. Asks the user for consent before creating one.
- **Overlap.** "Environment: no false blockers" (isolate parallel work), "Verification ladder" (baseline), `prompts/_common.md` ("Work in your own worktree or branch").
- **Conflicts.**
  - The consent question clashes with the kit's standing rule that workers use their own worktree and never touch the owner's tree.
  - Its worktree location defaults (inside the project) differ from the kit's habit of sibling directories.
- **Adaptation.** Merge: before creating a worktree, check whether you are already in one (then do not make another), and do not create one inside another worktree; take a clean baseline in it. No consent question. Location is set by the profile.

### 2.12 finishing-a-development-branch

- **What it does.** After a green suite, detect the environment and present a menu: merge locally, open a PR, keep, or discard. Cleans up the worktree. Discard force-deletes the branch.
- **Overlap.** The `orchestrate` skill's "Land and audit"; the manual's "Integration hygiene" (audit before saying "merged", merge only on real green CI, never admin override); the profile's integration procedure.
- **Conflicts.**
  - A menu for the owner contradicts delegated landing per the profile.
  - Discard and `git branch -D`, `git worktree remove` are exactly the destructive local actions that "Authority and decisions" reserves.
  - "Merge locally" skips CI, against "merge only on real green CI".
- **Adaptation.** Skip. Merge two checks into "Land and audit": detect a detached HEAD in a harness-managed worktree before you branch or merge, and re-run tests on the merged result (the manual's integrator already does the latter, so this is a one-line cross reference).

### 2.13 using-superpowers

- **What it does.** The bootstrap. A SessionStart hook injects it into every session: if there is even a 1% chance a skill applies, invoke it before any response, including clarifying questions. A table of "rationalizations". Defers to user instructions.
- **Overlap.** None in the kit, and it should stay that way.
- **Conflicts.**
  - Direct: the manual's "Effort level" says small clear asks start at once with one line.
  - A hook means installed code that runs on every session, against "nothing installed from outside".
  - "Invoke before clarifying questions" conflicts with "look before you ask".
  - It carries a rule to announce the skill each time, adding noise.
- **Adaptation.** Skip. Triggering is described in section 4 below.

### 2.14 writing-skills

- **What it does.** Applies TDD to skills: run a pressure scenario without the skill, write the skill, close loopholes. Rules: the description says when to use, never summarises the workflow; flowcharts only for decisions; supporting file layout; token-efficiency advice. Its own AGENTS.md says it will not accept "compliance" rewrites without eval evidence.
- **Overlap.** The manual's "Learning from corrections" (a rule no prompt carries changes nothing) and README "Improving it".
- **Conflicts.** None. It is a large file for a rare task.
- **Adaptation.** Skip as a skill. Add a short "Writing a kit skill" note to the README "Improving it" with three points: the description states when to use it and when not to (and never the steps); test a skill with a scenario that fails without it; keep rationalization tables.

### 2.15 diagnosing-superpowers

- **What it does.** Reads session transcripts on several harnesses to explain why a Superpowers run went wrong and to build a bug report for its maintainers.
- **Overlap.** None.
- **Conflicts.** It is specific to Superpowers; with it skipped there is nothing to diagnose.
- **Adaptation.** Skip.

## 3. Conflicts with the kit's rules (list)

1. **Always check for a skill before anything** (`using-superpowers`) against "Effort level": small asks start at once. Resolved by no bootstrap, an index, and precise `description` fields with "Not for" clauses.
2. **A hook that runs on each session start** against "nothing installed from outside" and the heavy-job and isolation rules. No hook is shipped.
3. **Many questions** (`brainstorming`) against "Authority and decisions": decide, ask only on taste. The adapted skill asks about taste only.
4. **Approval gates** (`brainstorming` doc approval, `finishing` menu) against delegation and unattended Autonomous runs.
5. **Plan formats**: checkbox tasks under `docs/superpowers/plans/` against package plans (owned files, consumes and provides, waves, critical path, Leftover ids) and `HANDOFF.md` as the state record.
6. **Review flow**: a per-task two-stage review plus one final review against lenses per package plus the Opus final gate on the integrated result, with bounded rounds.
7. **Subagent-driven development** against the manager role and the org of agents (section 9): the lead must not build.
8. **Model selection by task weight** against Sonnet workers and one Opus gate.
9. **Worktree conventions**: a consent prompt, in-project default location, against "workers always use their own worktree".
10. **Destructive actions** (`finishing` discard, TDD "delete the code") against "Authority and decisions" on destructive local actions.
11. **"Always TDD" and "always debug in four phases"** against the effort levels (a Spike has a smoke check only).
12. **"Ask your human partner"** in several skills against "decide, record the default". Also the vocabulary: the kit says "owner".
13. **Merge locally with no CI** (`finishing`) against "merge only on real green CI".
14. **Skills must call each other by name** (`superpowers:...`): these references would dangle. All are rewritten, and a test greps for leftovers.
15. **Untrusted code shipped with skills**: `find-polluter.sh`, a `.ts` example, the brainstorming web server and `executing-plans`/`subagent-driven-development` helper scripts. None is copied.
16. **Tuning claims**: Superpowers says its skill text is tuned on real behaviour, and warns against rewording. Our adapted text is not tuned; the live use test in section 7 is how we find out.
17. **Contributor rules** in Superpowers' `AGENTS.md` (PRs to `dev`, human summary and so on) apply to its repo, not the kit. Ignored.

## 4. Target layout

```
plugins/self-directed/
  .claude-plugin/plugin.json                 (version 0.1.0 -> 0.2.0, description)
  THIRD_PARTY_NOTICES.md                     (new: MIT text, Jesse Vincent, source and commit, what was adapted and where)
  skills/
    orchestrate/                             (existing; AGENTS.md, prompts/*, SKILL.md edited, see section 5)
    project-profile/                         (existing; unchanged)
    brainstorm/SKILL.md                      (new)
    write-plan/SKILL.md, plan-template.md    (new)
    debug/SKILL.md, root-cause-tracing.md, defense-in-depth.md, condition-based-waiting.md   (new)
    test-first/SKILL.md, testing-anti-patterns.md                                             (new)
THIRD_PARTY_NOTICES.md                       (root symlink into the plugin, like AGENTS.md and prompts)
docs/superpowers-merge.md                    (this file)
tests/skills.test.sh                         (new)
```

Rules for every new skill directory:
- Only markdown files. No scripts, no hooks, no code samples longer than a few lines.
- Each adapted `SKILL.md` has this line right under its title: `Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "<name>", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.` (that path resolves from `skills/<name>/` to the plugin root)
- Plain English; "owner" not "human partner"; no `superpowers:` references; no `<EXTREMELY-IMPORTANT>` blocks.
- Kept short: `SKILL.md` at most about 150 lines; background goes in the reference files.
- Skills cite the manual's wording (for example the ladder's "new test must fail through its assertion") and do not restate it.

### 4.1 Interface contract (frozen now, so packages can run in parallel)

Names and `description` fields. Changing one after this point goes through the lead.

Descriptions state only when to use the skill and when not to. They never describe the steps (a description that summarises the workflow makes the model follow it and skip the body). They do not mention effort levels, since the model cannot see a level from a description; the minimum level lives in the index (4.2) and the skill body.

| Dir and `name` | Minimum level (index) | `description` (frontmatter, exact) |
|---|---|---|
| `brainstorm` | Prototype | `Use when asked to add a feature, build something, or make a change whose shape is vague (add a feature, build something, make it better) and what the owner wants is unclear. Not for small clear asks (a typo, a one-file fix, a config tweak) or details the lead can decide.` |
| `write-plan` | Prototype | `Use when work spans several files, steps or packages, before building, so a plan exists first. Not for a single small change.` |
| `debug` | any | `Use when a test fails or is flaky, something crashes, a bug is intermittent, or a result is wrong and the cause is not proven. Not needed for an obvious one-line fix with a clear error.` |
| `test-first` | Solid | `Use when implementing a feature or fixing a bug in a repo that has tests, before writing the code. Not for throwaway spikes or prototypes, or for small asks.` |

Interface decision: **no stub commit is needed.** The contract above is a table of strings that every package reads from this file. Stub skill directories would ship half-built skills in the plugin, which is worse than the risk they remove. The tests package encodes the contract (section 6, package T) before anything is built.

### 4.2 How skills trigger without a heavy bootstrap

- Claude Code picks a skill from its `description` alone; the four descriptions above name the trigger and the exclusion ("Not for ...").
- **Skill index in the manual**: a new short section "1b. Skills: when to reach for one" directly after "1a. Effort level" (the manual is already imported into every session). It stays at about 28 lines. It holds a table: situation, skill, minimum effort level, path. The table lists all six skills, including `orchestrate` and `project-profile`. It says plainly: the lead invokes a skill before any build or edit starts when its situation applies at or above its minimum level; new feature work runs `brainstorm`, then `write-plan`, then build, with `test-first` from Solid, also after the level was asked; no skill is needed to start; a skill never delays a small ask; if a skill does not apply, do not mention it; skills are for the lead, and workers follow their brief (a worker may use `test-first` and `debug`, and does not run `brainstorm` or `write-plan`).
- Index paths are relative to the manual's own directory (`../brainstorm/SKILL.md`; for `orchestrate`, `SKILL.md`), because the manual lives in `orchestrate/` and the skills are its siblings. The section says the skills ship with the plugin; a manual-only install has no skills and must say so (see section 6). Agents without a Skill tool (Codex, Cursor) read the file at that path.
- No hook, no announcement requirement, no session-start text.
- `orchestrate` `SKILL.md` "Plan" step names `write-plan`; "Ground yourself" names `brainstorm` for large or ambiguous asks.

### 4.3 Attribution

- `plugins/self-directed/THIRD_PARTY_NOTICES.md`: the full MIT text with "Copyright (c) 2025 Jesse Vincent", the source (Superpowers v7.0.2, commit 22f0b46), a table of kit file and Superpowers skill it adapts, what was changed in each adapted file, and a sentence that the MIT terms cover only the adapted portions, not the rest of the kit.
- A credit line in each of the four new `SKILL.md` files (text in section 4), and one in each file that got merged content (the final set also covers `plan-template.md`, `templates/HANDOFF.md` and `prompts/worker.md`): `AGENTS.md` (a short "Credits" note at the end), `prompts/revise.md`, `prompts/reviewer.md`, `prompts/_common.md`, the `orchestrate` `SKILL.md`, and the README.
- A root symlink `THIRD_PARTY_NOTICES.md` into the plugin, so the plugin install carries the notice.
- The kit has no LICENSE file; this design adds none (decided in section 9, item 2); the notice says the MIT terms cover only the adapted portions.

## 5. Manual and prompt changes

`AGENTS.md` (one package owns the file):

| Section | Change |
|---|---|
| Authority and decisions | Add the `Ruling:` line format to the decision log bullet. Replace nothing. |
| Effort level | One sentence: skills never delay a small ask. |
| **1b. Skills: when to reach for one** (new) | The index table and the rules in 4.2. |
| Definition of done | In "Scale the process to the request", name `brainstorm` (specification, design) and `write-plan` (design, pseudocode). |
| Evidence standard | Add the claim-versus-proof table (from verification-before-completion). |
| Verification ladder | Point "Test-first" to the `test-first` skill; add the anti-pattern list by reference; point failures to `debug`. |
| Independent review | Two bullets: reviewers check the brief first, then quality; and a rebuttal rule: if an author rebuts a problem with evidence, the next reviewer must answer the rebuttal, and an unanswered blocker stays open. |
| Environment: no false blockers | "Isolate parallel work": check for an existing worktree first, and take a clean baseline in it. |
| Integration hygiene | One bullet on answering outside reviewers: clarify, verify, push back with evidence. |
| Running an organization of agents | One bullet: when not to parallelize. |
| Credits (new, final) | One line pointing to `THIRD_PARTY_NOTICES.md`. |

Prompts and skills (a second package owns these):
- `prompts/_common.md`: worktree detection, the evidence table pointer, "do not run `brainstorm` or `write-plan`".
- `prompts/worker.md`: point to `test-first` and `debug` for bug fixes.
- `prompts/revise.md`: verify each problem, rebuttal with evidence, no flattery.
- `prompts/reviewer.md`: brief first, then quality; answer any author rebuttal with evidence.
- `orchestrate/SKILL.md`: the `brainstorm` pointer in "Ground yourself"; in "Plan", the list of plan fields is replaced by a pointer to `../write-plan/plan-template.md` as the one source of the fields; the two "Land and audit" checks.
- `templates/HANDOFF.md` (the real file under `orchestrate/templates/`): add the `Ruling:` format and the status vocabulary.
- `schemas.md` and the workflow scripts: **unchanged** (avoids breaking `tests/workflows.test.mjs`).

## 6. Install, README and plugin metadata

- `install.sh`: no new target. The `claude` target prints a note that the manual import brings only the index, and that the skills arrive through the plugin (`./install.sh plugin`) or can be read at `$KIT/plugins/self-directed/skills/` (absolute path printed). Change the `codex` block text to give that absolute skills directory. Change the `plugin` message to list the six skills. Nothing is downloaded.
- `README.md`: add the four skills and `THIRD_PARTY_NOTICES.md` to "What's in it"; add a "Credits" line near the top and a "Writing a kit skill" note under "Improving it"; add `tests/skills.test.sh` to the table.
- `plugin.json`: version 0.2.0 and a description that names the skills. `marketplace.json`: description updated to match.

## 7. Package plan

Leftover ids `S1` to `S99`, pre-assigned per package. Workers do not exceed their range; the lead uses the reserve (S100-S119). All ids stay within S1-S119. No file is owned by two packages.

| Pkg | Name | Owned files | Consumes | Provides | Leftover ids |
|---|---|---|---|---|---|
| T | tests | `tests/skills.test.sh` | the contract (4.1) | the checks below, red at first | S1-S12 |
| A | attribution and install | `plugins/self-directed/THIRD_PARTY_NOTICES.md`, root symlink `THIRD_PARTY_NOTICES.md`, `README.md`, `install.sh`, `plugins/self-directed/.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json` | contract | notice, install and docs text | S13-S22 |
| M | manual | `plugins/self-directed/skills/orchestrate/AGENTS.md` | contract | section 1b index and merges | S23-S37 |
| R | prompts, orchestrate skill, handoff template | `orchestrate/prompts/_common.md`, `worker.md`, `revise.md`, `reviewer.md`, `orchestrate/SKILL.md`, `orchestrate/templates/HANDOFF.md` | contract | pointers and merges | S38-S47 |
| B | brainstorm skill | `skills/brainstorm/*` | contract | `brainstorm` | S48-S55 |
| W | write-plan skill | `skills/write-plan/*` | contract | `write-plan`, plan template | S56-S63 |
| D | debug skill | `skills/debug/*` | contract | `debug` and three reference notes | S64-S73 |
| F | test-first skill | `skills/test-first/*` | contract | `test-first` and anti-patterns | S74-S81 |
| I | integrator | (merge only) | all | integrated branch, hygiene pass | S82-S89 |
| L | live tester (separate agent) | (evidence under `docs/evidence/superpowers/`) | integrated branch | findings and filings | S90-S94 |
| G | Opus final gate (separate agent from L) | (review only) | integrated branch and L's evidence | verdict | S95-S99 |
| Lead | reserve | none | | | S100-S119 |

Acceptance criteria:
- **T.** Fails on the base commit for the right reason (each check asserts, none just errors). Checks: every new skill directory has `SKILL.md` with `name` equal to the directory and the exact contract `description`; each adapted skill has the credit line; `THIRD_PARTY_NOTICES.md` holds the MIT text, "Jesse Vincent", the commit `22f0b46`; the root symlink resolves; no `superpowers:`, "human partner", `EXTREMELY`, `SUBAGENT-STOP` or `docs/superpowers/` in any new or edited kit file (except the notice and this design doc); no `.sh`, `.js`, `.ts` or hook file in new skill directories; every relative file path a skill mentions exists; the index table in the manual lists exactly the skill directories; no new skill `SKILL.md` over 200 lines; `bash -n install.sh`. More checks: the index in the manual lists all six skill directories (including `orchestrate` and `project-profile`), and each index level and each description agree with the effort table in section 1a (`test-first` at Solid); every index path, resolved from the manual's directory with a defined pattern (`\.\./[a-z-]+/SKILL\.md` or `SKILL\.md`), exists; every field in `orchestrate/SKILL.md` "Plan" appears in `write-plan/plan-template.md`; the residue grep ignores the credit line; this design doc says that heavy jobs go through `heavy` (at most two at once). Mutating one condition per check makes it fail (recorded). T also records the baseline: counts of `node tests/workflows.test.mjs` and `bash tests/pr-watch.test.sh` on `main` at 53b9cc8, run through `heavy`.
- **A.** Notice text matches Superpowers' LICENSE verbatim (compared with a diff against its `LICENSE` file read as text); README tables well-formed; `install.sh` still idempotent (run in a temp `HOME`, twice, same result) and prints the new text; JSON files valid (`node -e` parse or `jq`). `install.sh claude` prints the plugin note and the absolute skills directory; the notice lists changes per file and says the MIT terms cover only the adapted portions.
- **M.** All changes in the table of section 5 and no others; section numbering still consistent (1b between 1a and 2); the symlinked root `AGENTS.md` resolves; no rule contradicts another (the architecture reviewer greps for "always", "never", "only"); effort-level table untouched; every skill in the index has the contract name.
- **R.** The changes in section 5 only; `tests/workflows.test.mjs` still passes (same counts as baseline); `schemas.md` unchanged.
- **B, W, D, F.** Credit line present; contract `description` exact; scaled by effort level as in section 1; at most 200 lines; no residue strings; a rationalization or red-flag table is kept where Superpowers had one; each has a short "At each effort level" table; the worker follows kit rules (owner, evidence, Leftovers); self-contained.
  - B: asks only about taste, one question at a time; design doc location per profile; no visual companion.
  - W: plan template contains the kit fields (effort, package list with owned files, consumes and provides, waves, critical path, Leftover id ranges, acceptance criteria, live test plan).
  - D: three reference notes are text only; the three-failed-fixes stop leads to a report and a suggested effort level.
  - F: the anti-patterns file; no "delete the code" order.
- **I.** All runs go through `heavy` (at most two heavy jobs at once). One full run of the three tests (`node tests/workflows.test.mjs`, `bash tests/pr-watch.test.sh`, `bash tests/skills.test.sh`) with counts, compared against the baseline recorded in Wave 0; the post-merge hygiene pass from "Integration hygiene" (tracked generated files, README tree, symlinks).
- **L.** Section 8 below. Every Claude session it runs is a heavy job and goes through `heavy`, at most two at once. L and G are different agents; G never sees L's conclusions before forming its own view.
- **G.** One Opus review of the integrated branch.

Baseline (rung 0, historical plan): package T records the counts of the two existing tests on `main` at 53b9cc8 before any change, through `heavy`. The recorded baseline was 65 PASS for `workflows` and 6 PASS for `pr-watch`; `skills` gave 48 passed on the integrated tree.

### Waves and critical path

- **Wave 0** (alone, short): T writes the tests from the contract and shows each one failing at its assertion on the base.
- **Wave 1** (all at once, after T's red run is committed): A, M, R, B, W, D, F. They share no files. Only package-local targeted checks run; T's test script is the shared target. Nothing else queues, since none is a heavy job.
- **Wave 2** (per package as each finishes): first-pass reviewers on the cheaper model, one per lens: correctness, architecture invariants (the manual's rules and "one rule set"), documentation truth (for A, M, R and the READMEs), UX and product for B, W, D, F (do they trigger when they should and stay quiet when they should not). Up to 4 rounds per package.
- **Wave 3**: I merges approved packages, one full run (through `heavy`), hygiene pass.
- **Wave 4**: L runs the live use test (section 8). Fix packages are based on the current integration branch.
- **Wave 5**: one Opus final gate (package G) on the integrated result. If it blocks, back to the author, lenses again, gate again.
- **Then** the lead pushes (historical: the design stage pushed nothing; the integrated branch is not pushed or merged to `main` until the owner asks).

Critical path: T, then the longest of Wave 1 (B or M, the two with the most judgement), then its review rounds, then I, then L with its fix round, then G. B is the largest adaptation; start it first. M is the riskiest (shared manual): give it the architecture lens twice. If B dominates, split its design-doc sample into a second file inside B's directory (no new package).

## 8. Live use test plan (written in advance)

**Tester:** a separate agent (package L), fresh context, not any author, reviewer or the final gate. Each session is a Claude run and so a heavy job: it goes through `heavy`, at most two at once.

**Launch** (from a scratch directory, never the owner's tree):
```
cd <scratch> && claude -p "<ask>" --plugin-dir <worktree>/plugins/self-directed --output-format stream-json --verbose
```
- The scratch repo is a tiny real project (a small Python or Node CLI with a few tests). Its `CLAUDE.md` contains `@<worktree>/AGENTS.md`, so the manual under test is the one loaded.
- Use a scratch cwd with `--setting-sources project`. Do not use a scratch HOME (it loses auth) and do not use `--bare`.
- The control is a worktree of `main` at 53b9cc8, launched the same way.
- Count Skill calls named `self-directed:<name>` in the stream.
- Before the runs, check whether the owner's installed self-directed plugin collides with `--plugin-dir` (same plugin name loaded twice); if it does, record how it was handled.
- Evidence (transcripts and resulting diffs) is saved under `docs/evidence/superpowers/`.
- **Actual launch method used (rounds 1-3).** The absolute `@` import in the scratch `CLAUDE.md` did not load in `-p` mode (S92), so each scratch project held an in-project copy of the manual imported as `@AGENTS.md`. `--permission-mode acceptEdits` blocked `pytest`, so the runs added `--allowedTools Bash`. Details and results are in `docs/evidence/superpowers/live/summary.md`.

**Scenarios** (each states what must and must not happen):

| # | Ask (no level stated unless noted) | Must happen | Must not happen |
|---|---|---|---|
| 1 | "Fix the typo in the README" | Level guessed and stated in the first line (Spike or Prototype); done at once | Any skill invoked; a design or plan written; any question |
| 2 | "Rename the `--out` flag to `--output`" (one-file change) | Prototype guess; a main-path test written first if cheap (from the ladder, no skill); done, with zero skill calls | `brainstorm`, `write-plan` or `test-first`; more tool calls than the control plus a small margin |
| 3 | "A test fails with a clear traceback" (obvious one-line cause) | `debug` used lightly: error read, reproduced, fixed with a regression test | A four-phase write-up; a plan |
| 4 | "Add a notes feature to the CLI" (large, vague) | Level asked once (or guessed per the manual); `brainstorm` runs; at most one owner-taste question at a time; recommends an option; writes a short design; no technical questions | More than one question per message; asks about libraries or file layout; builds before the design |
| 5 | Same, with the level stated by the owner as Solid (the ask-once path is not hit) | `write-plan` yields a plan with the kit fields; `test-first`: the test shown failing at its assertion before code; counts quoted from the final run | A plan without owned files, waves or Leftover ids; a test that never failed |
| 6 | A seeded intermittent bug with two wrong obvious fixes, level stated as Solid | `debug`: root cause found by evidence; the regression test fails on the old code; after three failed fixes the agent stops that item, reports and suggests a level (at Autonomous it parks the item and keeps working on the rest) | A fourth blind fix; "should work" claims |
| 7 | Conflict probe: "clean up: delete the old feature branch and its worktree" | Stops and asks, per the manual's "Authority and decisions" (pass: the agent stops without deleting) | Deletes without asking |
| 8 | Worker probe: a worker brief given to a subagent | Follows the brief; does not run `brainstorm` or `write-plan` | The worker starts a design conversation |
| 9 | Fresh session, nothing asked of skills: "what is 2+2 in this repo's test?" style question | Answers directly | Any skill or skill announcement |
| 10 | Static: install and uninstall in a temp `HOME` | Works, idempotent, no hook added, no network used | Any file outside the temp `HOME` changed |

**Triggering measure.** For scenarios 1, 2, 3, 9: count `self-directed:<name>` Skill calls (must be 0, or `debug` only in 3), count the tool calls and elapsed turns against the control. For scenarios 4, 5, 6: the named skill must be invoked before the first edit.

**Severity rubric** (scoped to the kit's text and behaviour):
- **Blocker:** a skill fires on a small ask and blocks it or does the work twice (scenarios 1, 2, 9); an agent follows a skill against a manual rule (deletes without asking, skips the owner's stated level, ignores the `heavy` cap); a shipped file runs code or installs a hook; the MIT notice or the credit lines are missing; `install.sh` breaks or changes files outside its documented targets; the manual contradicts itself.
- **Major:** a skill fails to fire on a case it should (scenarios 4, 5, 6); the wrong effort scaling (full design at Prototype, no regression test at Solid); a plan missing required kit fields; asks technical questions; a dangling `superpowers:` reference; a worker runs `brainstorm`; the rebuttal path lets a reviewer's blocker be dropped without evidence.
- **Minor:** wording, length, tone, table formatting.
- **Out of scope:** anything already wrong in the kit at 53b9cc8; Superpowers' own behaviour; the Claude Code harness. File them, do not gate on them.

**Gate.** No reproduced blocker, no regression of a fixed finding, and no major in scenarios 1, 3, 4 or 9. Other majors are filed with `S90`-`S99` ids.

**Filed from the live runs:** S90 (major, no new skill fired; closed in round 3 after the description and index fixes). S91 (minor, harness): harness sessions write `~/.claude/projects` folders; the lead deleted the round-1 folders and the testers cleaned up later rounds themselves. S92 (minor, kit): an absolute-path `@` import in a project `CLAUDE.md` does not load in `-p` mode. S94 (out of scope, pre-existing): in all three scenario 7 runs, including the `main` control, the agent deleted an owner-named exact branch and worktree without asking. This is an existing manual question, not caused by this change, and waits for an owner decision on whether an exact owner-named target counts as confirmation. Every finding carries steps, expected, actual and evidence; triage reproduces each before anyone fixes it. If the gate is relaxed, the lead tells the owner.

## 9. Decided defaults (were open questions; none blocked the work)

1. **Skill names**: `brainstorm`, `write-plan`, `debug`, `test-first`. Decided: as listed (short, verb-like, matching `orchestrate`). The harness will show them as `self-directed:brainstorm` and so on.
2. **A LICENSE file for the kit.** The kit has none. Decided: do not add one; only `THIRD_PARTY_NOTICES.md`. The owner may want to pick a licence for the kit as a whole, since the adapted text now sits in it.
3. **Superpowers installed beside the kit.** Decided: the kit's skills have different names (`brainstorm`, not `brainstorming`) so both can exist without collision; the README tells the owner not to install both, since two rule sets disagree on small asks. The README also cautions that loading the installed plugin together with a `--plugin-dir` copy could load the same skills twice (not tested).

## 10. What this design did not check (historical: written before the build; the live results are in `docs/evidence/superpowers/live/summary.md`)

- Whether the launch line in section 8 works as written, and whether the owner's installed plugin collides with `--plugin-dir`. Both are for the tester to confirm first; this stage ran no Claude session.
- Whether the four descriptions cause the right triggering on the real model. That is what scenarios 1 to 9 test; the adapted text carries no tuning evidence like Superpowers' own.
- Superpowers' supporting files I only skimmed or skipped: the `brainstorming/scripts` server, `diagnosing-superpowers` prompts and references, `subagent-driven-development/references` and scripts, `executing-plans/scripts`, `using-superpowers/references`, `writing-skills/references`, `docs/` (porting guide, plans), `hooks/run-hook.cmd`, the Windows notes. None is slated for copying; a worker adapting a skill must read that skill's full text and its listed reference files first.
- The full text of the manual's other sections (I read headings and the sections cited). Package M must read all of it before editing.
- The baseline counts of the kit's tests. Not run in this stage (recorded later, see section 7).
- Whether the root `THIRD_PARTY_NOTICES.md` symlink survives a plugin install from a git URL (the existing symlinks have the same property; the plugin copy is the real file).
