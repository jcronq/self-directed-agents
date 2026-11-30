---
name: test-first
description: Use when implementing a feature or fixing a bug in a repo that has tests, before writing the code. Not for throwaway spikes or prototypes, or for small asks.
---

# Test first

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "test-driven-development", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

**Level check, first.** If the effort level is below Solid, stop here and follow the manual's verification ladder (`../orchestrate/AGENTS.md`, section 4). Spike stops at a smoke check. Prototype writes main-path tests, first if that is cheap. This skill adds nothing at those levels and no questions.

From Solid up, the rest applies. If you are a worker, the same holds: follow your brief, then this skill for the loop.

If you didn't watch the test fail, you don't know it tests the right thing.

## At each effort level

| Level | What to do |
|---|---|
| Spike | Not used. Smoke check. |
| Prototype | Not used. Main-path tests, first if cheap (the ladder). |
| Solid | The loop below for every behaviour change and bug fix, with a mutation shown failing for each guard. Targeted tests while iterating; the full suite once at the end. |
| Autonomous | The same, and the evidence (failures at the assertion, mutations, counts) kept for review. |

## The loop

The ladder already sets the rules: test-first, a new test must fail through its assertion (an import error or missing symbol does not count), a guard needs a mutation shown failing, and never weaken, skip or delete a test to get green. Follow its wording; it is not repeated here.

1. **Red.** Write one small test for one behaviour. Use real code; a mock only when the real thing is slow or external. Run it. Check that it fails at the assertion, with the message you expected, because the feature is missing and not because of a typo.
   - It passes at once: it tests existing behaviour. Fix the test.
   - It errors: fix the error and rerun until it fails properly.
2. **Green.** Write the simplest code that passes. Add nothing the test does not ask for.
3. **Verify green.** Run the targeted tests: the ones you touched and the tests of modules you touched. They pass. Don't run the full suite on every iteration. Run it once at the end of your package (once per round), through `heavy`, per the ladder. Name every failure that run shows in your report, even one you did not cause. Quote counts from this run (manual section 3).
4. **Refactor,** only when green: remove duplication, improve names, extract helpers. Add no behaviour.
5. Repeat for the next behaviour.

For a bug fix, the first test reproduces the bug. It proves the fix and guards against a return. If the cause is unknown, find it first with the `debug` skill.

## Code written before its test

Set it aside; don't delete it. Move it out of the working tree (a scratch file or a branch you created), write the test first, watch it fail at the assertion, then write the code again from the test. Don't paste the old code back and don't adapt it. If the old code is on a branch or in a tree you did not create, the manual's rule on destructive local actions applies: ask before deleting anything.

## Good tests

Read `testing-anti-patterns.md` when writing or changing a test, adding a mock, or adding a helper only tests use. In short:

| Quality | Good | Bad |
|---|---|---|
| Minimal | One thing. "and" in the name: split it. | `validates email and domain and whitespace` |
| Clear | The name describes the behaviour. | `test1` |
| Real | Real code under test. | Asserting on a mock |

## Rationalizations

| Excuse | Reality |
|---|---|
| "Too simple to test" | Simple code breaks. The test takes 30 seconds. |
| "I'll test after" | A test written after passes at once, which proves nothing. You never saw it fail. |
| "Tests after reach the same goal" | Tests after answer "what does this do?". Tests first answer "what should this do?". |
| "Already tested by hand" | Hand testing leaves no record and can't be rerun. |
| "Setting the code aside wastes the time" | The time is spent either way. Code you can't trust is the waste. |
| "Keep it as reference" | You will adapt it, and that is testing after. |
| "Need to explore first" | Fine. Treat the exploration as a spike, then start the loop. |
| "Hard to test" | Then it is hard to use. Simplify the interface. |
| "It will slow me down" | It catches bugs before the commit and lets you refactor safely. |
| "Existing code has no tests" | You are changing it, so add a test for the change. |

## Red flags: set the code aside and restart the loop

- Code before the test, or tests added "later".
- The test passes at once, or you can't say why it failed.
- "Just this once", "it is the spirit that counts", "this is different".

## When stuck

| Problem | Do |
|---|---|
| Don't know how to test it | Write the API you wish you had, and the assertion first. |
| The test is too complicated | The design is too complicated. Simplify the interface. |
| Everything must be mocked | The code is too coupled. Inject the dependency. |
| The setup is huge | Extract helpers. Still huge: simplify the design. |

## Done when

- Every new behaviour has a test that was seen failing at its assertion.
- Each guard has a mutation shown failing.
- The full suite is green, with counts from this run, and any failure is named.
- Output has no new warnings or errors.
