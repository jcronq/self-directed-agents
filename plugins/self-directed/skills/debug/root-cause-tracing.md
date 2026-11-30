# Root cause tracing

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "systematic-debugging", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

Bugs often show up deep in the call stack: a file in the wrong place, a database opened with the wrong path. Fixing where the error appears treats the symptom. Trace backward until you find the original trigger, then fix there.

Use it when the error is deep in execution, the stack is long, or it is unclear where bad data began.

## The process

1. **Observe the symptom.** Example: "git init failed in the source directory".
2. **Find the immediate cause.** The line that directly does it (git init run with an empty working directory).
3. **Ask what called it, and with what value.** Walk up the chain, one caller at a time, and note the value at each step. Here the directory was an empty string, which resolves to the current working directory.
4. **Keep going up** until you reach the first place the value went wrong. Here a test read a temp-directory variable before its setup hook had set it.
5. **Fix at that source.** Here: make the variable fail loudly if read before setup.
6. **Then add checks at the layers in between**: see `defense-in-depth.md`.

Never fix only the place where the error appears.

## When you cannot trace by hand

Add instrumentation just before the dangerous operation (not after it fails). Log the argument, the working directory, the relevant environment variables, a timestamp, and a captured stack. In tests, write to standard error, because a logger may be silenced. Run once, and search the output for your marker. The stack names the test or caller and the line; look for a pattern (the same test, the same parameter).

## Finding which test pollutes shared state

If a file, directory or setting appears during a test run and you do not know which test makes it, bisect. Run the test files one at a time, and after each run check whether the unwanted thing now exists. Stop at the first test that creates it, then trace inside that test. If you script this, keep the script in your own scratch area; the kit does not ship one. Test runs are heavy jobs, so run them through `heavy` as the manual says.

## Worked example

Symptom: a `.git` directory appeared in the source tree during tests. Chain: git init ran in the current directory, because the project directory argument was empty; the session creation passed it on; the test had read a temp-directory variable before setup. Root cause: a top-level read of a value that was still empty. Fix: the variable now throws if read before setup. Defense added at four layers. Result: the full suite passed and the problem could not recur.
