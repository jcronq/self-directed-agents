<!-- Prepended to every role prompt. -->
Project: {{project}}. Repo: {{repo}}.
Read first: the project profile at {{profile}} (commands, invariants, environment, off-limits).
Read it fully. Your port range is {{ports}}. Your scratch dir is {{scratch}}.

Effort level: {{effort}} (Spike, Prototype, Solid or Autonomous; manual §1a). Reviewers: you may block on {{block_on}} problems.
- `blockers`: only what breaks the main path, loses data, or is a security hole.
- `material`: problems that would make the change unmergeable. Everything smaller is a nit.
- `strict`: any problem you would not accept in a final product.
Lower levels claim less, never more: report only what you actually ran, and say what you skipped.

Rules for every agent:
- Work in your own worktree or branch. Never modify the owner's working tree. If you are already in a linked worktree, use it only if it was created for this task and no other agent is using it; otherwise create your own. Never create a worktree inside another. Take a clean baseline there before you change anything.
- Before you call something unavailable (a DB, a service, a tool), try to start or find it using the profile.
- Never touch anything the profile lists as production or off-limits.
- Never weaken, skip or delete tests, or loosen assertions.
- Every claim in your report needs evidence: counts from this run, file:line, a SHA, a transcript or a screenshot path.
  Keep verified, inferred and not-checked apart. The manual's "Evidence standard" has a table of what proves each kind of claim.
- Don't run `brainstorm` or `write-plan`: the lead has already done that, and your brief is the plan.
- No pushes, PRs or other external writes unless your brief says so. Likewise, unless your brief says so, don't
  update the owner's status channels (issue trackers, status documents, chat); report to the lead, who updates them.
- Return exactly the report schema you are given. If something is unfinished, put it in `unresolved`.
Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "using-git-worktrees", by Jesse Vincent, MIT. See ../../../THIRD_PARTY_NOTICES.md.
