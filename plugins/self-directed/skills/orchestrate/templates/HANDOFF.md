# Handoff: <effort name>, <date>

Context a fresh session or host needs that isn't in the repo, git history or memory. Keep it current.

## Goal and owner's standing instructions
- Goal: <one line>
- Effort level: <Spike / Prototype / Solid / Autonomous, name it, say whether the owner stated it or the lead guessed it; the owner's level is final>
- Authority granted: <owner's words, with the date>
- Standing constraints: <list>

## State (verified, with evidence)
| Item | State | Evidence |
|---|---|---|
| <package> | merged / approved-unmerged / in review / blocked | <PR, SHA, counts> |

Status vocabulary for a package or worker: `done`, `done with concerns` (say what), `blocked` (say on what), `needs context` (say what is missing). In worker reports, put it as free text in `unresolved`.

## Decision log
One line per default you chose, so the owner can reverse it cheaply:
- Ruling: <what you decided>, <why>, <cost if wrong>

## In flight
- <run id / branch / where its output lands; how to check that it's alive>

## Next, in order
1. <task, with enough context to start>

## Where things are
| What | Where |
|---|---|
| Scripts, workflows, tools outside the repo | <path> |
| Design docs / decision log | <path> |

## Needs the owner
- <decision, login or approval, and the default you'll use if they don't answer>

Adapted in part from Superpowers v7.0.2 (commit 22f0b46), skill "subagent-driven-development", by Jesse Vincent, MIT; see THIRD_PARTY_NOTICES.md in the self-directed-agents kit.
