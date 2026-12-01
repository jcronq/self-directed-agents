# pr-watch: PR and issue watcher that wakes the agent

Polls one PR or one issue (and optionally its Jira ticket) and writes one wake mail per change, so the agent that owns the PR
hears about every review, comment and check instead of discovering them days later (manual §8).

It mails on: a new head, changed checks, a changed review decision or mergeable state, a changed merge state, new
comments, inline comments and reviews from anyone but you, and unresolved review threads. It does not baseline
what already exists: on the first pass it mails the unresolved threads and the comments newer than your own latest
comment or review ("no reply from you at start"). When the PR is no longer open it mails once and exits.

Issue mode (`ISSUE=<n>`, see "Modes") mails on a changed label or assignee set and on new comments by anyone but you; on the first pass it mails the comments with no reply from you, and when the issue is closed it mails once and exits.

The script carries the line `# pr-watch-api: 2` in its first 20 lines, so a tool can tell this version (modes and state files below) from an older one.

```bash
MAIL_BOX=~/agent-mail/me REPO=owner/name ISSUE=45 pr-watch.sh   # watch an issue
MAIL_BOX=~/agent-mail/me REPO=owner/name PR=123 pr-watch.sh   # loops every 60 s until the PR closes
MAIL_BOX=~/agent-mail/me REPO=owner/name PR=123 ONCE=1 pr-watch.sh   # one pass, then exit
```

Needs `gh` (authenticated), `jq`, `perl`, and bash 3.2 or later, plus `python3` when `JIRA_API_SCRIPT` is set. Run one watcher per PR or issue you own, in the background. A PR pass makes five `gh` calls (the PR view, three REST comment lists, one page of review threads; more only when threads page); an issue pass makes two.

A failed `gh` or `jq` call skips the whole pass: nothing is mailed, no state is written, and one line goes to stderr (with `ONCE=1` the exit status is 1). A failure therefore never looks like "no comments" and never baselines. Review threads are paged until `hasNextPage` is false; threads whose last comment is yours are not reported.

| Variable | Default | Meaning |
|---|---|---|
| `REPO` | required | `OWNER/REPO`, or `HOST/OWNER/REPO` for GitHub Enterprise (calls then use `--hostname HOST`) |
| `PR` | one of `PR`, `ISSUE` | PR number (digits) |
| `ISSUE` | one of `PR`, `ISSUE` | Issue number (digits); setting both exits 2 |
| `ME` | `gh api user --jq .login` (with `--hostname HOST` for a `HOST/OWNER/REPO`) | Your GitHub login; its comments are not reported (matched case-insensitively). Must match `[A-Za-z0-9_-]`, else exit 2 |
| `INTERVAL` | `60` | Seconds between passes: digits with an optional fraction (`0.5`), above 0 |
| `ONCE` | unset | Any value: one pass, then exit |
| `MAIL_BOX` | required (or `MAIL_ROOT` + `MAIL_TO`, giving `$MAIL_ROOT/$MAIL_TO`) | The mailbox directory, an absolute path; the script exits 2 with an error if neither is set. `MAIL_TO` must have no `/`, `..`, whitespace, control characters or leading dash |
| `MAIL_ABOUT` | unset | Value for an optional `about:` header line in each mail; no newline or control characters (exit 2) |
| `DELIVERY` | `wake` | `wake` or `ambient`: the mailbox subdirectory the mails are written into (`$MAIL_BOX/<DELIVERY>/`); anything else exits 2 |
| `SINGLE` | unset | Any value: exit 3 at start when `watch.json` in the state folder names a live `pr-watch` process with the recorded start time; a dead pid or a different start time is stale and does not block. The check and the write of `watch.json` happen under a `watch.lock` directory, removed once `watch.json` is written (a lock whose owner is dead is ignored), so two simultaneous starts cannot both win. Implies the state files |
| `BACKOFF` | unset | Any value: after failed passes sleep `min(INTERVAL * 2^n, 900)` seconds (`n` = consecutive failures; the 900 s cap applies even when `INTERVAL` is above 900); a good pass goes back to `INTERVAL` |
| `OBSERVE` | unset | Any non-empty value: write the state files below. They are also written when `WATCH_ID`, `SINGLE` or `ISSUE` is set; a PR watch with none of these writes only the files it always did |
| `WATCH_ID` | unset | An id from a supervisor, recorded in `watch.json` as `watchId` |
| `GH` | `gh` | The gh binary; point it at a stub to simulate failures (`tests/pr-watch.test.sh`) |
| `STATE_DIR` | `~/.pr-watch` | An absolute path when set. State goes in `$STATE_DIR/state-<repo>-<pr>/` for a PR and `state-<repo>-issue-<n>/` for an issue (`/` in the repo becomes `_`; leading zeros of the number are dropped) |
| `JIRA`, `JIRA_ME`, `JIRA_API_SCRIPT` | unset | Optional Jira part, see below; `JIRA` must be a key like `ABC-123` |
| `JIRA_META_EVERY` | `600` | Seconds between reads of the Jira ticket status and title; cached in the state folder, and only read when the state files are on |

Input is checked before anything runs; a bad value exits 2 with a message. Exactly what is checked:

- `REPO`: `OWNER/REPO` or `HOST/OWNER/REPO`; no leading `-`, whitespace, control characters or `..`.
- `PR`, `ISSUE`: digits only (leading zeros are dropped: `007` is `7`).
- `JIRA`: a key matching `^[A-Z][A-Z0-9_]+-[0-9]+$`.
- `INTERVAL`: digits with an optional fraction, above 0.
- `DELIVERY`: `wake` or `ambient`.
- `ME`: after lower-casing only `[a-z0-9_-]`.
- `MAIL_BOX`, and `MAIL_ROOT/MAIL_TO` as a whole: an absolute path without control characters; `MAIL_TO` also without `/`, `..`, whitespace or a leading dash.
- `MAIL_ABOUT`: no newline or other control characters.
- `STATE_DIR`: an absolute path without control characters, when set.


## Modes

- **PR** (`PR=<n>`): mails as described at the top.
- **Issue** (`ISSUE=<n>`): subjects `Issue <n>: ...`, header `kind: issue-update`; mails on a changed label set, a changed assignee set, new comments by anyone but `ME`, the first-pass unanswered comments, and a closed issue (subject "Issue N is CLOSED", once, then exit 0).
- **Jira** is not a mode of its own: `JIRA` attaches a ticket to a PR or issue watch.

## State files

Written next to the other state files when observation is on (see `OBSERVE`). `watch.json` and `status.json` are written to a temporary file and renamed; `events.jsonl` is appended one line at a time. A failure to write any of them never fails a pass.

- `watch.json`, once at start: `v`, `kind` (`pr` or `issue`), `repo`, `number`, `mailBox`, `delivery`, `intervalSec`, `pid`, `startedAt` (UTC ISO time of the process start, read from `ps`); `jira`, `about` and `watchId` only when set.
- `status.json`, after every pass, also a failed one: `v`, `ts`, `ok`, `error` (when not ok), `consecutiveFailures`, `intervalSec`, `ended` (`closed` or `merged`, set when the item closed), `exitCode` (added by an `EXIT` trap), `item` (title, url, state, draft, labels, commentCount, review, checks, mergeState, jiraStatus, jiraTitle; PR and issue fill what they fetched; `commentCount` is the comments by others for a PR and all comments for an issue). A failed pass keeps the item of the last good pass.
- `events.jsonl`: one line `{ts, subject, kind, mail}` per mail sent, `mail` being the file name without `.md`.

## Mail protocol (a dependency)

The script assumes a file-based agent mailbox: each wake mail is a markdown file with a small front-matter header
(`from`, `subject`, `kind: pr-update` or `issue-update`, and `about` when `MAIL_ABOUT` is set), written to `$MAIL_BOX/tmp/<name>.md` and then renamed into
`$MAIL_BOX/wake/` (or `ambient/` with `DELIVERY=ambient`) so a reader never sees a half-written file. Something on the other side must watch the delivery directory and
start or resume the agent. Both directories are created if missing. If your setup differs, change `send()`.

Example (the owner's setup, not a default): `MAIL_ROOT=$HOME/agent-mail MAIL_TO=ui-agent MAIL_ABOUT=chat`.

## Jira (optional)

Set `JIRA=KEY-123`, `JIRA_ME="Your Display Name"` (your own comments are ignored) and `JIRA_API_SCRIPT=/path/api.py`
(a script that answers `python3 api.py get <rest path>` with the Jira REST JSON). When `JIRA` or `JIRA_API_SCRIPT`
is unset, the Jira part is skipped. The first pass records existing Jira comments as the baseline. A failing Jira call skips the pass like a failing `gh` call. With the state files on, the ticket status and title are read at most every `JIRA_META_EVERY` seconds and shown in `status.json`.

## Dry run

From a checkout of the kit, with the stub `gh` (no GitHub call is made):

```bash
T=$(mktemp -d)
GH=$PWD/tests/stubs/gh REPO=owner/name PR=123 ONCE=1 MAIL_BOX=$T/box STATE_DIR=$T/state \
  bash plugins/self-directed/skills/orchestrate/scripts/pr-watch.sh
ls $T/box/wake $T/state/*
```
