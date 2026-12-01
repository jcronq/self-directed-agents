# Testing anti-patterns

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "test-driven-development", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

Read this when writing or changing tests, adding mocks, or adding a helper only tests use. Two rules cover all of it:

1. Every test names the break it catches.
2. Every test exercises the real thing.

A test written first and seen failing against real code has already shown it can fail.

## Name the break

Before the test body, name the production change that should make the test fail, and say whether that change is a bug or a decision.

- **Derive expected values by hand.** Use literals or hand-checked fixtures. An expectation computed by the code under test passes whatever that code does.

```typescript
// Bad: the same builder computes both sides, so it is always true
const expected = buildSearchQuery({ tag: 'urgent' });
expect(buildSearchQuery({ tag: 'urgent' })).toBe(expected);

// Good: a hand-derived literal
expect(buildSearchQuery({ tag: 'urgent' })).toBe('tag:"urgent"');
```

- **No change detectors.** If only an intentional decision can fail the test (a constant's value, exact message wording, private structure), it fires on redesign and sleeps through bugs. Test the behaviour that depends on the decision: not `expect(MAX_RETRIES).toBe(5)`, but "a failing call is retried 5 times and the 6th attempt never happens".
- **Behaviour, not text.** A check that a script or config contains an exact line only proves the source is the source. Run it on controlled input and assert outputs, side effects or exit codes.
- **Your code, not the framework.** Test the contract your code makes at its edges: the route you register, the query you emit, the payload you produce. Trivial constructors and getters earn a test only when they validate, normalize, default, derive, enforce or cause a side effect.

Gate: if you cannot name a production change that would fail the test, redesign it around something observable. If the expected value reuses the code's own logic, replace it with a literal.

## Exercise the real thing

- **A mock earns no assertions.** An assertion on a mock passes when the mock is present and fails when it is absent; it says nothing about the component.

```typescript
// Good: real behaviour
expect(screen.getByRole('navigation')).toBeInTheDocument();

// Bad: mock existence
expect(screen.getByTestId('sidebar-mock')).toBeInTheDocument();
```

- **Mock at the right level.** Learn every side effect of the real method before replacing it. Mock the slow or external operation and keep real whatever the test depends on. When unsure, run the test against the real implementation first.

```typescript
// Bad: the mock swallows the config write that duplicate detection reads
vi.mock('ToolCatalog', () => ({
  discoverAndCacheTools: vi.fn().mockResolvedValue(undefined)
}));

// Good: mock only the slow server startup; the config write stays real
vi.mock('MCPServerManager');
```

- **Make doubles specific.** When arguments, call counts or order are part of the contract, assert them. Give each branch (success, error, malformed) its own fixture, so the wrong branch cannot satisfy the test.
- **Mirror real data completely.** Mock the whole structure, not only the fields the test reads. Partial mocks pass while integration breaks.
- **Production classes carry production methods only.** Cleanup that only tests call lives in test utilities, not as `destroy()` on the production class.
- **Prefer real components over complex mocks.** When mock setup outgrows the test, switch to an integration test.

Gate: before adding a mock, list the real method's side effects and keep real the ones the test needs. About to assert on the mock itself? Unmock it or delete the assertion.

## The mutation check

Before finishing, mentally mutate the production code. At least one test should fail for each realistic mutation:

- a wrong constant or argument;
- the wrong branch handler;
- a missing state change or side effect;
- an empty or default return;
- missing validation for zero, empty, null, unauthorized or malformed input.

For a guard, run the mutation for real and show the test failing (the manual's verification ladder). A mutation nothing catches means the behaviour is unprotected or the test is tautological.

## Warning signs

- Setup and assertion share one object, so equality is guaranteed.
- The test can fail only by crashing or a missing selector.
- It fails on every intentional change and never on accidental breakage.
- Expected values hide behind loops, builders or helpers.
- It exists for coverage and checks no outcome.
- An assertion targets a `*-mock` test id, or fails if you remove the mock.
- A method is called only from test files.
- Mock setup is over half the test, or you can't say why the mock is needed.
