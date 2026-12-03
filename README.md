# self-directed-agents

An operating manual and toolkit that make coding agents work **self-directed, to verified completion**:
deciding instead of asking, proving claims with evidence, getting independent review, and accepting work by
actually using the product.

It is distilled from a long autonomous run. What made that run effective was not the model or the project.
It came down to five habits:

1. **A written grant of authority.** Decide, record the default, keep going. Ask only about irreversible
   actions, taste, or credentials.
2. **Reports that force evidence.** "Done" requires test counts from this run, a live check and SHAs. A green
   CI that ran zero tests counts as nothing.
3. **Review by someone other than the author,** split by lens (correctness, architecture invariants, UX, documentation truth), with
   a cheap first pass then a strongest-model final gate, bounded revise rounds, and no integration of unapproved work.
4. **A live use test as the acceptance gate.** Agents use the running product through its real interface:
   a browser for UIs, real requests for APIs, the shell for CLIs. Findings need repros, and the gate has an
   explicit rule for when to stop.
5. **Corrections become rules,** written as rule / Why / How to apply, and pushed into the prompts agents
   actually receive.

Credits: several skills and rules are adapted from [Superpowers](https://github.com/obra/superpowers) by Jesse Vincent (MIT). See `THIRD_PARTY_NOTICES.md`.

Do not install this kit's plugin next to Superpowers: the two rule sets disagree on small asks. Do not load the installed plugin together with a `--plugin-dir` copy of it either: it could load the same skills twice (not tested).

Work is organized the way a team would: a lead plans, an architect fixes interfaces, one worker builds each
package in parallel, reviewers gate each package as it finishes, and an integrator merges them (manual §9).

## What's in it

| Path | What | Works with |
|---|---|---|
| `AGENTS.md` | The operating manual: how to work. Short, generic, no project facts | Any agent |
| `templates/PROJECT_PROFILE.md` | Per-repo facts: verification recipe, use-test interface, invariants, environment, off-limits | Any agent |
| `templates/HANDOFF.md`, `templates/memory-note.md` | Resume a long effort on a fresh session or host; record a correction | Any agent |
| `prompts/` + `schemas.md` | Role prompts (worker, lens reviewers: correctness, architecture, UX, documentation truth; final reviewer, use tester, triage, integrator) and the report schemas | Any orchestrator, or by hand |
| `plugins/self-directed/` | Claude Code plugin: `orchestrate`, `project-profile`, `brainstorm`, `write-plan`, `debug`, `test-first` and `tech-writing` skills, plus two Workflow scripts (`reviewed-build`, `acceptance-gate`) | Claude Code |
| `plugins/self-directed/skills/orchestrate/scripts/pr-watch.sh` (docs in `pr-watch.md`; `pr-watch` on PATH after `install.sh claude`) | PR, issue, whole-repo and mentions watcher (`PR=`, `ISSUE=`, `REPO_WATCH=1` or `MENTIONS_WATCH=1`): wakes the agent on new heads, checks, reviews, comments, unresolved threads, label and merge-state changes, and reports already-unanswered comments at start; repo mode mails new items, comments, reviews, new heads, closed, merged and reopened for every issue and PR of a repo (silent first pass); mentions mode records the account's mentions, review requests and assignments in a state file (no mail, read-only); `JIRA_DETECT=1` finds the Jira key in a PR; `CONFLICT_CHECK=1` (repo mode, marker 5) trial-merges pairs of open PRs in a local bare repository (no checkout) and writes `conflicts.json`, `CONFLICT_OVERLAP=1` also lists clean pairs that touch the same files (needs git 2.38; disk capped at 2000 MB); optional `WATCH_ROLE`, `DELIVERY`, `SINGLE`, `BACKOFF` and state files | `gh`, `jq`, bash |
| `tests/workflows.test.mjs` | Control-flow tests for the Workflow scripts with a mocked `agent()` (`node tests/workflows.test.mjs`) | Node |
| `tests/skills.test.sh` | Offline checks of the skills (including `tech-writing`): names, descriptions, credit lines, notice text, no leftover Superpowers residue (`bash tests/skills.test.sh`) | bash |
| `tests/pr-watch.test.sh` | Offline test of the PR, issue, repo and mentions watcher (marker 5, read-only GETs only), of Jira detection and of the conflict check (real git on local temp repos), with stub `gh` and Jira (`tests/stubs/`) (`bash tests/pr-watch.test.sh`) | bash |
| `tests/pr-watch-compat.test.sh` | Compatibility guard: the PR-mode mails and state files of the watcher against a recorded golden (`bash tests/pr-watch-compat.test.sh`) | bash |
| `plugins/self-directed/skills/{brainstorm,write-plan,debug,test-first}/` | Four skills adapted from Superpowers: turn a vague big ask into a design, write a plan in the kit's package shape, find a root cause before fixing, test first. Each is scaled by effort level and never delays a small ask | Claude Code (plugin), or read as markdown |
| `plugins/self-directed/skills/tech-writing/` | Technical-writing rules paraphrased from Google's courses (52 rules, 10 core in the manual's section 12): documents, READMEs, error messages, reports, review findings, an LLM-writing part and a self-editing checklist. Used at any effort level; a small ask uses only the checklist | Claude Code (plugin), or read as markdown |
| `THIRD_PARTY_NOTICES.md` | Superpowers MIT notice and what was adapted, file by file | Any |
| `extras/stop-evidence-hook/` | Optional Stop hook that bounces "done" claims made without evidence | Claude Code |

`AGENTS.md`, `prompts/`, `schemas.md`, `THIRD_PARTY_NOTICES.md` and the files in `templates/` are symlinks into the plugin, so
there's one copy of each. On Windows, clone with `core.symlinks=true`.

**Effort scale.** Every request runs at a stated effort level, named Spike, Prototype, Solid or Autonomous (from least to most effort), that sets how thorough design, review, fixing, live testing and integration are (manual §1a). The owner's level always wins and is final. If it is unstated, the lead guesses it for small, clear asks (usually Spike or Prototype, stated in its first line with how to change it) and starts at once, and asks once for large, ambiguous or high-stakes asks; nothing escalates silently. Both Workflow scripts require an explicit `effort` arg (`spike`, `prototype`, `solid` or `autonomous`, case-insensitive; 1–4 still accepted), which the lead decides and passes (the scripts never guess), and throw without one; it sets the defaults for lenses, review rounds, final gate and live-run depth, and explicit args still override. Callers written before the scale must now pass `effort` (`autonomous` reproduces their old behaviour).

`reviewer_model` now sets only the final gate; set `review_model` to put the lens reviewers on a stronger model.

## Install

```bash
git clone <this repo> ~/dev/self-directed-agents
cd ~/dev/self-directed-agents
./install.sh claude              # import the manual into ~/.claude/CLAUDE.md (index only; skills come from the plugin)
./install.sh codex               # reference it from ~/.codex/AGENTS.md
./install.sh project ~/dev/myrepo   # seed PROJECT_PROFILE.md in a repo
./install.sh plugin              # prints the /plugin commands for the skills and workflows
./install.sh uninstall           # removes the global blocks again
```

None of it depends on a claude.ai account. The manual is plain markdown, and the plugin installs from any git
URL or local path. For other agents (Cursor, Copilot, Aider, etc.), point their rules file at `AGENTS.md`, or
paste it in.

Then, in a repo: create the profile (the `project-profile` skill, or fill in the template), and hand the agent
a goal with authority. For example: "Ship X. You run it; ask only about irreversible things."

## Distribution

- **Source of truth:** this git repo. Version it and tag releases, because agents' behavior changes when it does.
- **Personal machines:** clone it and run `./install.sh claude codex plugin`. `git pull` updates everything,
  because the global instructions import the file rather than copying it.
- **Work machines without your accounts:** mirror the repo to the work git host, or vendor it (it's
  dependency-free). The plugin can be added from a local path.
- **Teams:** add the repo as a Claude Code plugin marketplace in a shared project `.claude/settings.json`,
  commit each repo's `PROJECT_PROFILE.md`, and keep `AGENTS.md` org-wide.
- **Keep project facts out of AGENTS.md.** Anything specific to one repo goes in that repo's profile. The manual
  stays generic so it can be shared as-is.

## Improving it

When an agent fails in a new way, or the owner corrects one, add the lesson to the manual if it's generic,
or to the profile if it's specific to the repo. Then update the prompt or schema that should have prevented
it. A rule that no prompt carries doesn't change behavior.

### Writing a kit skill

Adapted from Superpowers' `writing-skills`. Three points:

- The `description` says when to use the skill and when not to. It never lists the steps, because a model that reads the steps follows them and skips the body.
- Test a skill with a scenario that fails without it. Run the scenario first, write the skill, then run it again.
- Keep rationalization tables: they list the excuses an agent gives for skipping a rule, with the answer to each.
