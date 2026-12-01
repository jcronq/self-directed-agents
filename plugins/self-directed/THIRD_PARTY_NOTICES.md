# Third-party notices

This kit adapts parts of **Superpowers** by Jesse Vincent.

- Source: Superpowers v7.0.2, commit `22f0b46`, read as text. No executable code, script or hook was copied or run. Illustrative code samples are kept in `test-first/testing-anti-patterns.md`.
- License: MIT. The full notice follows, unchanged.

## Superpowers license (MIT)

MIT License

Copyright (c) 2025 Jesse Vincent

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## What was adapted, and what was changed

| Kit file | Superpowers skill | What was changed |
|---|---|---|
| `skills/brainstorm/SKILL.md` | brainstorming | Reduced to questions about the owner's taste, one at a time; technical details are decided by the lead. Skipped at Spike, one short message at Prototype. Design doc location comes from the project profile. Visual companion dropped. |
| `skills/write-plan/SKILL.md`, `plan-template.md` | writing-plans, executing-plans (the one paragraph on who runs the plan) | Rewritten around the kit's packages, waves, owned files, Leftover id ranges and acceptance criteria. Short plan in the reply at Prototype, plan file at Solid and Autonomous. |
| `skills/debug/SKILL.md`, `root-cause-tracing.md`, `defense-in-depth.md`, `condition-based-waiting.md` | systematic-debugging and its three supporting notes | Root-cause-first rule kept and tied to the evidence standard. Scaled by effort level. After three failed fixes it stops, reports and suggests an effort level. Code samples removed from the notes. |
| `skills/test-first/SKILL.md`, `testing-anti-patterns.md` | test-driven-development and `test-driven-development/writing-good-tests.md` (the anti-patterns note) | Defers to the verification ladder below Solid. The order to delete code written before the test is removed. Anti-patterns kept as text. |
| `skills/orchestrate/AGENTS.md` | verification-before-completion, receiving-code-review, requesting-code-review, using-git-worktrees, finishing-a-development-branch, dispatching-parallel-agents, subagent-driven-development, using-superpowers | Short merged rules only: claim-versus-proof table, brief-first review and rebuttal rule, existing-worktree check, answering outside reviewers, when not to parallelize, the skills index (section 1b), and a Credits note. |
| `skills/orchestrate/prompts/_common.md`, `worker.md`, `revise.md`, `reviewer.md` | the same review, worktree and TDD skills | Pointers to the new skills, worktree detection, verify-then-rebut wording for revisions, brief-first reviewing. |
| `skills/orchestrate/SKILL.md` | brainstorming, writing-plans, finishing-a-development-branch | A `brainstorm` pointer, the plan fields moved to the `write-plan` template, two "Land and audit" checks. |
| `skills/orchestrate/templates/HANDOFF.md` | subagent-driven-development | The `Ruling:` format and a status vocabulary. |
| `README.md` | writing-skills | A short "Writing a kit skill" note in "Improving it", and a credits line. |

Superpowers skills not listed here (executing-plans as a skill, writing-skills as a skill, diagnosing-superpowers) were not adopted. Their ideas, where used, are in the files above.

## Scope of the MIT terms

The MIT terms above cover only the adapted portions of the files in the table. They do not cover the rest of the kit. The kit has no license file of its own.
