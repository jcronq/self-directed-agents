# Condition-based waiting

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "systematic-debugging", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

Flaky tests often guess at timing with a fixed delay. They pass on a fast machine and fail under load or in CI. Wait for the condition you care about, not for a guess about how long it takes.

## When to use it

- Tests with arbitrary delays (sleep, set-timeout calls).
- Tests that pass sometimes, or time out when run in parallel.
- Waiting for an asynchronous operation to finish.

Do not use it when the test is about timing itself (debounce, throttle). Then keep the delay and write down why.

## The pattern

Replace "sleep a while, then read the result" with "poll until the result exists, then read it". The polling helper takes a condition, a description and a timeout:

- It checks the condition about every 10 ms (faster wastes CPU).
- It reads fresh state on every check, never a copy taken before the loop.
- It always has a timeout, and the timeout error names what it was waiting for and how long.

Typical conditions: an event of a given type arrived, a state equals "ready", a count reached N, a file exists, or a compound condition holds.

## When a fixed delay is correct

Sometimes you need real elapsed time, for example two ticks of a tool that ticks every 100 ms. Then:

1. First wait for the triggering condition.
2. Base the delay on known timing, not a guess.
3. Add a comment saying why (for example "200 ms is two ticks at 100 ms").

## Evidence

After the change, run the flaky test repeatedly, and under load, and report the pass count as the evidence standard requires. One green run proves nothing for a flaky test. Repeated runs are heavy jobs and go through `heavy`.
