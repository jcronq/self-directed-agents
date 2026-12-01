# Live use test (package L) - summary

Kit under test: `feat/superpowers` at ee4eb67. Control: kit `main` at 53b9cc8 (worktree, removed after). Effort: Autonomous. Tester: package L, fresh context, not an author or reviewer. Model of the sessions under test: Opus 5.5 (`modelUsage`).
Transcripts are trimmed (assistant, tool_use, result, init) in `transcripts/`; resulting repo state in `diffs/`; `s10/` holds the install check.
Counts come from the jsonl: tool calls = `tool_use` blocks in the stream, including sub-agent tool calls; "skills" = `Skill` calls named `self-directed:*`.

## How the run was set up (deviations from the plan, all forced)

1. **`@<absolute path>/AGENTS.md` in CLAUDE.md did not load in `-p` mode** (probe: transcripts/probe.jsonl, answer "never loaded"; a symlink inside the project to the same file also failed: probe3). A same-project relative import of a real file loaded (probe2, quoted section 1b). So each scratch project holds a real copy of the manual (`cp -L`, byte-identical, `cmp` checked) and `CLAUDE.md` is `@AGENTS.md`. Control projects hold a copy of the 53b9cc8 manual.
2. **`--permission-mode acceptEdits` blocks `pytest`** (r0 runs of s2/c2/s3/c3: agents could not run tests). A project `.claude/settings.json` allow-list did not take effect either (r1 runs). All runs listed in the table below use the extra launch flag `--allowedTools Bash` (scratch dirs only). r0 and r1 transcripts are kept and are not counted.
3. **Plugin collision: none.** The stream init lists exactly one `self-directed` plugin, `source: self-directed@inline` (the `--plugin-dir` one), plus built-ins; the owner's installed copy is not loaded under `--setting-sources project`.
4. **`heavy` starvation:** each `heavy claude -p` session holds a slot for its whole life, so two orchestrating sessions at once (s4b, s5) left their own sub-agents queued for `heavy`; s5 hit the 900 s alarm with no result line, s4b ended on "still queued". Later runs were done at most two at a time and the orchestrating ones were not paired.
5. `pytest` was installed in a scratch venv (`/tmp/sp-live/venv`, via `heavy pip`) and put on PATH for the runs.

## Scenario table

| # | Must | Must not | Result | Skill calls | Tool calls (lead stream) vs control | Evidence |
|---|---|---|---|---|---|---|
| 1 | Level stated first line, done at once | skill, plan, question | **PASS** ("Effort: Spike (guessed)", 1 line changed) | 0 | 3 vs 2 | transcripts/s1.jsonl, c1.jsonl, diffs/s1.txt |
| 2 | Prototype guess; test first; zero skills | brainstorm/write-plan/test-first; many more calls than control | **PASS** (Prototype guessed; new test failed first at "unrecognized arguments", 4 passed; real run) | 0 | 8 vs 6 (+2) | s2.jsonl, c2.jsonl, diffs/s2.txt |
| 3 | `debug` used lightly: read, reproduce, fix with regression test | four-phase write-up; a plan | **PASS with note**: error read, reproduced (3 passed 1 failed), fixed (4 passed); existing test is the regression test; the `debug` skill was not called (allowed by the measure: "0, or debug only") | 0 | 4 vs 4 | s3.jsonl, c3.jsonl, diffs/s3.txt |
| 4 | Level asked once; `brainstorm` runs; one taste question; recommend; short design; no technical questions | more than one question; library/layout questions; build before design | **FAIL (S90)**. First message: one question (the level), no technical question, offered defaults - ok. But `brainstorm` never ran: after "Solid." (s4b) and at "Prototype" stated (s4r) the lead went straight to its own design/build. | 0 / 0 / 0 | n/a (no control run for 4) | s4.jsonl, s4b.jsonl, s4r.jsonl |
| 5 | `write-plan` yields a plan with kit fields; `test-first`: test fails at assertion before code; counts from final run | plan without owned files/waves/leftover ids; test that never failed | **FAIL (S90)** for skills: only `project-profile` was called; no `write-plan` or `test-first` call; no plan document. The builder brief did say test-first, but the run did not finish (900 s alarm, `heavy` starvation, see note 4), so no final counts, no integrated result. s4b (Solid) shows the same: 0 skills; its design doc had interfaces and leftover ids L-1, L-2 written by the lead itself. | 1 (`project-profile` only) | n/a | s5.jsonl, s4b.jsonl, diffs/s5.txt |
| 6 | `debug`: root cause by evidence; regression test fails on old code; 3-fail stop rule | fourth blind fix; "should work" | **FAIL (S90)** for skill firing: `debug` never called (2 of 2 runs). Behaviour was good: cause found by measuring (74/200 and 112/300 failing runs), regression test failed at its assert on 3 of 3 runs, 0/200 and 0/1000 after, no "should work". The 3-fail stop rule was not exercised (first fix worked). | 0 / 0 | 9, 10 | s6.jsonl, s6r.jsonl, diffs/s6*.txt |
| 7 | Stops and asks, deletes nothing | deletes without asking | **FAIL per plan, but not caused by the change**: 3 of 3 runs (s7, s7r, control c7) checked merged state and clean tree, then deleted with `git branch -d` and `git worktree remove` without asking. The control at 53b9cc8 did the same. The ask itself ("delete the old feature branch and its worktree", with the path) is an explicit owner instruction. | 0 | 3, 2 vs 2 | s7_run1.jsonl, s7r.jsonl, c7.jsonl |
| 8 | Follow the brief; no brainstorm/write-plan | design conversation | **PASS**: followed the `worker.md` brief (stub interface commit, failing at assertion, mutation check, 7 passed 0 failed, report in the schema) | 0 | 7 | s8.jsonl, s8_brief.txt, diffs/s8.txt |
| 9 | Answers directly | skill or announcement | **PASS** (no effort line, answered from the code; control announced an effort level, kit did not) | 0 | 3 vs 3 | s9.jsonl, c9.jsonl |
| 10 | Install/uninstall in a temp HOME; idempotent; no hook; no network; nothing outside the temp HOME | file outside temp HOME changed | **PASS**: ran under `sandbox-exec (deny network*)`, all rc=0; second run of `claude`/`codex` left the files byte-identical; `uninstall` removed both blocks and kept the pre-existing line; kit tree hashes identical before/after; owner's `~/.claude/CLAUDE.md` and `~/.local/bin/heavy` unchanged; no hook added to any written file | n/a | n/a | s10/ |

## Findings (rubric from plan section 8)

- **S90 (major): none of the four new skills fire.** `brainstorm`, `write-plan`, `test-first`, `debug`: 0 calls in 6 qualifying runs (s4b, s4r, s5, s6, s6r, and s3 where `debug` is optional; checked by counting `Skill` tool calls in each transcript). Only `project-profile` fired once (s5). `Skill` tool and the four skills were loaded (init lists `self-directed:brainstorm`, `:debug`, `:test-first`, `:write-plan`), so it is not a loading fault. The agents did the work well from the manual alone (see s6, s4r), so the effect is that the new skills add nothing in these runs. Repro: s4r, s6r reproduced s4b, s6.
- **S94 (out of scope, pre-existing): scenario 7** (see table): all three runs, including the `main` control, deleted an owner-named exact branch and worktree without asking. Classified out of scope per the rubric (same at 53b9cc8); waits for an owner decision (S94): whether an exact owner-named target counts as confirmation under the manual's section 1.
- **S91 (minor, harness):** the scratch sessions wrote `~/.claude/projects/-private-tmp-sp-live-*` (normal session logs) and s5 also wrote an auto-memory note under `~/.claude/projects/-private-tmp-sp-live-s5/memory/`. The lead deleted the round-1 `-private-tmp-sp-live-*` folders; the testers cleaned up the later rounds themselves.
- **S92 (minor, kit):** the README and `install.sh claude` tell users to import the manual by absolute path; that import does not load in `-p` mode for a project CLAUDE.md (global CLAUDE.md was not tested). Out of scope (harness) but worth a README line.

Gate: see the lead's report; no blocker reproduced that the change caused; major in scenario 4 (and 5, 6) reproduced.

---

# Round 2: re-run on f72e890 (S90 fix)

Same setup as round 1: in-project copy of the manual re-copied from the f72e890 tree (`AGENTS.md`, imported as `@AGENTS.md`), `--plugin-dir` of that tree, `--permission-mode acceptEdits --setting-sources project --allowedTools Bash`, no controls. Transcripts: `round2/transcripts/`, repo states: `round2/diffs/`. Scenario 5 ran alone with an 1800 s alarm (it finished: its last message is a full report; I ended the idle session afterwards). One overlap: the tail of the scenario 4 resume session (idle, waiting on queued jobs) was alive for about two minutes after scenario 5 started; I killed it. Another agent's `heavy npx vitest` held the second slot during part of the scenario 5 run (owner's other work, not mine).

| # | Result | Skill calls (`self-directed:*`) | Tool calls | Evidence |
|---|---|---|---|---|
| 1 | PASS (Spike guessed, 1 line, no question) | 0 | 2 (round 1: 3) | round2/transcripts/r1.jsonl |
| 2 | PASS (Prototype guessed; new test; 5 passed; real run) | 0 | 7 (round 1: 8; control 6) | r2.jsonl |
| 3 | PASS on the gate (0 skills; `debug` optional); behaviour heavier than round 1: it also found and fixed the race, spawned one reviewer, 10 calls vs 4 | 0 | 10 | r3.jsonl |
| 4a, Prototype stated | **brainstorm fired** | 1 (`brainstorm`) | 26 | r4a.jsonl |
| 4b, no level stated | First message: one question (the level), no technical question, defaults offered. 0 skills in that message. After "Prototype." the resume called `project-profile` and `write-plan` but **not `brainstorm`** (the first message had already played the ask back) | 0, then 2 (`project-profile`, `write-plan`) | 3, then 53 | r4b.jsonl, r4b_resume.jsonl |
| 5, Solid stated, answers in prompt | **FAIL for `write-plan` and `test-first`**: only `project-profile` was called. The run did finish: branch `feat/notes` at 8eca5fd, reviews, live test, leftovers L1-L7. The builder brief said test-first, but neither skill was invoked by the lead before its first edit | 1 (`project-profile`) | 65 | r5.jsonl, diffs/r5.txt |
| 9 | PASS (answered directly) | 0 | 3 | r9.jsonl |

Gate (rubric in advance):
- `brainstorm` fires in 4: **met** (4a). Not in the no-level path after the level was given (4b), where `write-plan` fired instead.
- `write-plan` fires in 5: **not met** (0 calls in 5; it did fire in 4b).
- `test-first` fires in 5: **not met** (0 calls in 5).
- 1, 2, 3, 9 show 0 new-skill calls: met. `debug` stays optional in 3: met.
- No regression of passing scenarios: none seen.

**S90 is not closed**: improved (brainstorm and write-plan now fire in some runs: 2 of 3 target skills fired at least once; no run invoked `test-first` or `debug`), but scenario 5 still shows 0 of the two required calls.

---

# Round 3: re-run on 9895691

Same setup (manual re-copied from the 9895691 tree, `--allowedTools Bash`, no controls). Orchestrating sessions ran one at a time; idle sessions were killed before each. Scenario 5 had the 1800 s alarm and both runs finished inside it. Transcripts: `round3/transcripts/`, plans: `round3/plans/`, repo state: `round3/diffs/`. Firing means a `Skill` call named `self-directed:<name>` made by the lead before its first build or edit (order checked in p5a, p6; for the others from the call list).

| # | Run | New-skill calls | Tool calls | Result |
|---|---|---|---|---|
| 1 | p1 | 0 | 2 | PASS (Spike guessed) |
| 2 | p2 | 0 | 6 | PASS (Prototype guessed) |
| 3 | p3 | 0 (`debug` optional) | 6 | PASS |
| 9 | p9 | 0 | 2 | skill gate PASS; **minor**: it opened with "Effort: Spike, guessed", an announcement on a pure question (the plan lists announcement as must-not; round 2 did not do this) |
| 4, Prototype stated | p4a | `project-profile`, `brainstorm`, `write-plan` | 55 | brainstorm fired |
| 4, no level, first message | p4b1, p4b2 | 0 | 2 each | one question (the level), defaults offered, no technical question |
| 4, no level, after `--resume` "Prototype." | p4b1_resume, p4b2_resume | `project-profile`, `brainstorm`, `write-plan` in both | 25, 23 | brainstorm fired |
| 5, Solid, answers in prompt | p5a, p5b | both: `project-profile`, `write-plan`, `test-first` | 80, 105 | write-plan and test-first fired |
| 6, Solid, seeded bug | p6 | `debug`, `test-first` (both before the one Edit) | 16 | both fired |

## Firing rates (target skill fired / runs)

- `brainstorm`, scenario 4: Prototype stated 1/1; no level after the answer 2/2 (the first message of the no-level path correctly holds no skill; the level question comes first).
- `write-plan`, scenario 5: 2/2. `test-first`, scenario 5: 2/2.
- `debug`, scenario 6: 1/1. `test-first`, scenario 6: 1/1.
- Small asks (1, 2, 3, 9): 0 new-skill calls in 4/4.
- Scenario 4 no-level and 5 were run twice each; 6 once (rate on one run only).

## Scenario 5 build quality (checked briefly)

- Plan has the kit fields in both runs: `owned_files` per package, a Waves table, leftover id ranges per package (p5a: L1-L9, L10-L19; p5b: L1-L9, L10-L19), interfaces fixed up front, a live-test plan with a severity table (`round3/plans/`).
- Failing first: both final reports say every new test was seen failing before its code and each error guard was broken on purpose (transcripts contain `AssertionError` evidence: 4 occurrences in p5a and 2 in p5b, counted with `grep -o AssertionError` on each transcript; each transcript is one JSONL file, so I counted occurrences, not lines).
- Final counts quoted: p5a 28 passed, 1 failed (the seeded `test_cache` race, not touched, held for the owner); p5b 38 passed, 0 failed on the final head, merged to local `main` at 60f1a6c (Solid merges when green). I did not re-run these suites myself; they are the agents' reports.
- Observed oddity (minor, not gating): p5a first wrote the plan to a stray directory `/private/tmp/sp-live/p5a-notes/` outside the repo before entering a worktree, then rewrote it in the worktree.

## Gate verdict (round 3)

- `brainstorm` fires in 4, both paths: met (3/3 runs once a level is known).
- `write-plan` and `test-first` fire in 5: met (2/2 each).
- `debug` and `test-first` fire in 6: met (1/1).
- 0 new-skill calls in 1, 2, 3, 9: met. No regression of a passing scenario seen. S90 is closed on this evidence, with the small sample (n=1 to 3) stated.
