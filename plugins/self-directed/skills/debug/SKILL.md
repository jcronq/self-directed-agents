---
name: debug
description: Use when a test fails or is flaky, something crashes, a bug is intermittent, or a result is wrong and the cause is not proven. Not needed for an obvious one-line fix with a clear error.
---

# Debug

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "systematic-debugging", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

**Rule:** find the root cause before you fix anything. A fix that only hides the symptom is a failed fix.

This skill is optional for an obvious one-line fix with a clear error (a typo, a wrong constant, a missing import). Read the error, make the fix, run the check, and move on. If that fix does not work, you were wrong about "obvious": use the steps below.

The manual's evidence standard and verification ladder apply throughout. This skill says how to find the cause; it does not restate those rules.

## At each effort level

| Level | What to do |
|---|---|
| Spike | Read the error, reproduce it, fix it. Nothing more. |
| Prototype | The same, plus a regression test for the fix. |
| Solid | All the steps below. The report names the root cause and the evidence for it. |
| Autonomous | The same as Solid, and a third failed fix follows the stop rule below. |

## Steps

1. **Reproduce.** Read the whole error and stack trace first: file, line, code. Find the exact steps that trigger it and run them. If it will not reproduce reliably, gather more data; do not guess. Check what changed recently (diff, commits, dependencies, config, environment).
2. **Find the root cause.**
   - If the system has several parts (CI, build, service, database), log what enters and leaves each boundary and run once. The evidence shows which part fails. Then look inside that part only.
   - If the error is deep in the call stack, trace it backward to where the bad value began: see `root-cause-tracing.md`.
   - Find similar code that works and list every difference between it and the broken code.
   - Write one hypothesis: "I think X is the cause because Y". Test it with the smallest possible change, one variable at a time. If it is wrong, form a new hypothesis; do not stack fixes.
   - If you do not understand something, say so and research it. Do not pretend.
3. **Fix, with a regression test that fails first.** Write the simplest test that reproduces the bug, and watch it fail through its assertion on the old code (the ladder's rule). Make one change at the root. No "while I'm here" cleanups. Then run the targeted tests, and the full suite once, as the ladder says. Report with evidence, as the manual's evidence standard requires. From Solid, invoke the `test-first` skill (Skill tool) for the regression test before the fix; below Solid, write the test per the manual's §4 ladder.

After the fix, consider adding checks at every layer the bad value passed through: see `defense-in-depth.md`. For flaky tests that guess at timing, see `condition-based-waiting.md`.

## Three failed fixes: stop

Count your attempts. If one fails, go back to step 1 with what you learned. After the third failed fix, make no fourth attempt. Three failures usually mean a wrong design, not a wrong hypothesis: each fix exposes new shared state or coupling elsewhere, or needs a large refactor, or creates new symptoms.

- **At Autonomous:** park that item, write up the three attempts and what each showed, suggest an effort level for a proper redesign ("Nothing escalates silently"), and continue with the other work.
- **Below Autonomous:** stop that item and report it to the owner with the same write-up, and suggest a level. Do not keep trying that item; keep working on the rest (manual section 1: park the item).

## Red flags: stop and go back to step 1

- "Quick fix now, investigate later."
- "Just try changing X and see."
- "Change several things, then run the tests."
- "Skip the test, I'll check by hand."
- "It's probably X."
- "One more attempt" after two failures.
- Proposing a fix before you have traced where the bad value came from.

## Excuses and replies

| Excuse | Reply |
|---|---|
| "It looks simple." | Simple bugs have root causes too, and the steps are quick for them. The light path above is for one-line fixes with a clear error. |
| "No time." | Guessing and re-guessing is slower. |
| "Fix first, test later." | An untested fix does not stick, and the test must fail first to prove anything. |
| "Several fixes at once saves time." | You cannot tell which one worked, and you cause new bugs. |
| "I see the problem." | Seeing a symptom is not knowing the cause. |

## If there is no root cause

If a full investigation shows the cause is environmental, timing-dependent or external, record what you checked, add suitable handling (retry, timeout, clear error message) and add logging for next time. Most "no root cause" cases are an investigation that stopped early.

## Reference notes

- `root-cause-tracing.md`: trace a bad value backward through the call chain.
- `defense-in-depth.md`: validate at every layer after the fix.
- `condition-based-waiting.md`: wait for a condition, not a guessed delay.
