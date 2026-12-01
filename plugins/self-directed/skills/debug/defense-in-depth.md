# Defense in depth

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "systematic-debugging", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

When a bug came from invalid data, one check in one place feels like enough. Other code paths, refactors and mocks can bypass it. Check at every layer the data passes through, so the bug is structurally impossible, not only fixed.

Different layers catch different cases: entry checks catch most bugs, business-logic checks catch edge cases, environment guards stop context-specific danger, and debug logging helps when the others fail.

## The four layers

1. **Entry point.** Reject clearly invalid input at the API boundary: empty, missing, wrong type, does not exist.
2. **Business logic.** Check that the data makes sense for this operation (for example, a project directory is required to set up a workspace).
3. **Environment guard.** Refuse dangerous operations in specific contexts (for example, in tests, refuse to run git init outside a temp directory).
4. **Debug instrumentation.** Log the context and a stack trace before the risky operation, for later forensics.

## Applying it

1. Trace the data flow: where the bad value starts and where it is used (see `root-cause-tracing.md`).
2. List every checkpoint it passes.
3. Add a check at each layer.
4. Test each layer: try to get past layer 1 and confirm layer 2 catches it. Each new check needs a test that fails through its assertion when the check is removed (the ladder's guard rule).

## Why all layers

In the example this note comes from, each layer caught something the others missed: different code paths skipped entry validation, mocks skipped business-logic checks, and some platforms needed the environment guard. Do not stop at one validation point.

Scale it to the level: at Spike and Prototype, add a layer only if it is cheap; at Solid and Autonomous, do it for any bug caused by invalid data.
