# pr-watch: PR, issue and whole-repo watcher that wakes the agent

Polls one PR, one issue (and optionally its Jira ticket) or a whole repository, and writes one wake mail per change, so the agent that owns the PR
hears about every review, comment and check instead of discovering them days later (manual §8).

It mails on: a new head, changed checks, a changed review decision or mergeable state, a changed merge state, new
comments, inline comments and reviews from anyone but you, and unresolved review threads. It does not baseline
what already exists: on the first pass it mails the unresolved threads and the comments newer than your own latest
comment or review ("no reply from you at start"). When the PR is no longer open it mails once and exits.

Issue mode (`ISSUE=<n>`, see "Modes") mails on a changed label or assignee set and on new comments by anyone but you; on the first pass it mails the comments with no reply from you, and when the issue is closed it mails once and exits.

Repo mode (`REPO_WATCH=1`, see "Modes") watches every issue and PR of one repository with a single process: the first pass records what is open and mails nothing, later passes mail what changed (new items, comments, reviews, a new head commit, closed, merged, reopened). Subjects carry the item number and the event, never the title.

The script carries the line `# pr-watch-api: 3` in its first 20 lines, so a tool can tell this version (modes, `WATCH_ROLE` and state files below) from an older one. Marker 3 added `WATCH_ROLE` and repo mode; marker 2 added issue mode and the state files.

```bash
MAIL_BOX=~/agent-mail/me REPO=owner/name ISSUE=45 pr-watch.sh   # watch an issue
MAIL_BOX=~/agent-mail/me REPO=owner/name PR=123 pr-watch.sh   # loops every 60 s until the PR closes
MAIL_BOX=~/agent-mail/me REPO=owner/name PR=123 ONCE=1 pr-watch.sh   # one pass, then exit
MAIL_BOX=~/agent-mail/me REPO=owner/name REPO_WATCH=1 INTERVAL=300 pr-watch.sh   # every issue and PR of the repo, never ends by itself
```

Needs `gh` (authenticated), `jq`, `perl`, and bash 3.2 or later, plus `python3` when `JIRA_API_SCRIPT` is set. Run one watcher per PR or issue you own, in the background. A PR pass makes five `gh` calls (the PR view, three REST comment lists, one page of review threads; more only when threads page); an issue pass makes two. A repo pass is described under "Calls per pass" below.

A failed `gh` or `jq` call skips the whole pass: nothing is mailed, no state is written, and one line goes to stderr (with `ONCE=1` the exit status is 1). A failure therefore never looks like "no comments" and never baselines. Review threads are paged until `hasNextPage` is false; threads whose last comment is yours are not reported.

| Variable | Default | Meaning |
|---|---|---|
| `REPO` | required | `OWNER/REPO`, or `HOST/OWNER/REPO` for GitHub Enterprise (calls then use `--hostname HOST`) |
| `PR` | one of `PR`, `ISSUE`, `REPO_WATCH` | PR number (digits) |
| `ISSUE` | one of `PR`, `ISSUE`, `REPO_WATCH` | Issue number (digits); setting both exits 2 |
| `REPO_WATCH` | unset | `1`: watch the whole repo (repo mode). With `PR` or `ISSUE` it exits 2 ("set PR, ISSUE or REPO_WATCH, only one"); so does `JIRA`; any other value exits 2. `REPO` must then use only letters, digits, `.`, `_`, `-` and `/` |
| `REPO_MAX_MAILS` | `20` | Repo mode: most mails one pass sends (digits, at least 1); the rest are summarized in one last mail |
| `REPO_MAX_ITEMS` | `10` | Repo mode: most changed PRs inspected (two calls each) in one pass (digits, at least 1); the rest wait in `pending` for the next pass |
| `WATCH_ROLE` | unset | `review` or `contribute` (anything else exits 2): adds a `role:` header line to every mail and `role` to `watch.json`. See "What the role is for" |
| `ME` | `gh api user --jq .login` (with `--hostname HOST` for a `HOST/OWNER/REPO`) | Your GitHub login; its comments are not reported (matched case-insensitively). Must match `[A-Za-z0-9_-]`, else exit 2 |
| `INTERVAL` | `60` | Seconds between passes: digits with an optional fraction (`0.5`), above 0 |
| `ONCE` | unset | Any value: one pass, then exit |
| `MAIL_BOX` | required (or `MAIL_ROOT` + `MAIL_TO`, giving `$MAIL_ROOT/$MAIL_TO`) | The mailbox directory, an absolute path; the script exits 2 with an error if neither is set. `MAIL_TO` must have no `/`, `..`, whitespace, control characters or leading dash |
| `MAIL_ABOUT` | unset | Value for an optional `about:` header line in each mail; no newline or control characters (exit 2) |
| `DELIVERY` | `wake` | `wake` or `ambient`: the mailbox subdirectory the mails are written into (`$MAIL_BOX/<DELIVERY>/`); anything else exits 2 |
| `SINGLE` | unset | Any value: exit 3 at start when `watch.json` in the state folder names a live `pr-watch` process with the recorded start time; a dead pid or a different start time is stale and does not block. The check and the write of `watch.json` happen under a `watch.lock` directory, removed once `watch.json` is written (a lock whose owner is dead is ignored), so two simultaneous starts cannot both win. Implies the state files |
| `BACKOFF` | unset | Any value: after failed passes sleep `min(INTERVAL * 2^n, 900)` seconds (`n` = consecutive failures; the 900 s cap applies even when `INTERVAL` is above 900); a good pass goes back to `INTERVAL` |
| `OBSERVE` | unset | Any non-empty value: write the state files below. They are also written when `WATCH_ID`, `SINGLE`, `ISSUE` or `REPO_WATCH` is set; a PR watch with none of these writes only the files it always did |
| `WATCH_ID` | unset | An id from a supervisor, recorded in `watch.json` as `watchId` |
| `GH` | `gh` | The gh binary; point it at a stub to simulate failures (`tests/pr-watch.test.sh`) |
| `STATE_DIR` | `~/.pr-watch` | An absolute path when set. State goes in `$STATE_DIR/state-<repo>-<pr>/` for a PR, `state-<repo>-issue-<n>/` for an issue and `state-<repo>-repo/` for a whole repo (`/` in the repo becomes `_`; leading zeros of the number are dropped) |
| `JIRA`, `JIRA_ME`, `JIRA_API_SCRIPT` | unset | Optional Jira part, see below; `JIRA` must be a key like `ABC-123` |
| `JIRA_META_EVERY` | `600` | Seconds between reads of the Jira ticket status and title; cached in the state folder, and only read when the state files are on |

Input is checked before anything runs; a bad value exits 2 with a message. Exactly what is checked:

- `REPO`: `OWNER/REPO` or `HOST/OWNER/REPO`; no leading `-`, whitespace, control characters or `..`.
- `PR`, `ISSUE`: digits only (leading zeros are dropped: `007` is `7`).
- `REPO_WATCH`: `1`; not together with `PR`, `ISSUE` or `JIRA`; `REPO_MAX_MAILS` and `REPO_MAX_ITEMS` digits, at least 1.
- `WATCH_ROLE`: empty, `review` or `contribute`; a closed set, so the header cannot carry a newline or any other text.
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
- **Repo** (`REPO_WATCH=1`, no `PR`, no `ISSUE`): header `kind: repo-update`; never ends by itself (no `ended` in `status.json`). See "Repo mode".
- **Jira** is not a mode of its own: `JIRA` attaches a ticket to a PR or issue watch.

## What the role is for

`WATCH_ROLE` is a header for the agent on the other side of the mailbox: `review` means "comment and review only", `contribute` means "may also change code to address comments". The script enforces nothing; it only names the role in each mail (`role: <value>`, after `kind:` and before `about:`) and in `watch.json`. With `WATCH_ROLE` unset or empty the mail bytes and `watch.json` are exactly as before, so a reader must treat a mail without `role` as "unknown" and not as either value.

## Repo mode

One process watches every issue and PR of the repo; it never starts a watcher per item.

- **First pass** (no `since` file): lists the open issues and PRs (`gh api --paginate`), records them in `items` with head `-`, writes `base` and `since`, and sends no mail. `since` and `base` are the largest `updated_at` in that response (the `Date` header of one extra call when the repo has no open item), never the local clock.
- **Later passes**: three lists (all issues and PRs, issue and PR conversation comments, inline review comments) with `since` set to the saved `since` minus 60 seconds (overlap for indexing lag), then, for each changed PR (plus the PRs in `pending`) up to `REPO_MAX_ITEMS`, the PR (state, merged, head, title) and its reviews. The overlap means the last-changed item is read again; the `seen` file keeps that from sending a mail twice.
- **Mails** (`kind: repo-update`), one per item and event per pass, in order of `updated_at`: `owner/name #<n>: new PR` or `new issue` (only for an item created after `base`), `closed`, `merged`, `reopened`, `new commit` (the head differs from a recorded one), `new comment` (issue, PR and inline comments of the item, one mail), `new review`. Comments and reviews by `ME`, and those created before `base`, are not mailed. The subject never carries the title. The body starts with the item URL, then `Title: <title on one line>`, then the lines (`<issue|inline|review> <id> <login> <time>: <first 300 characters>`). At most `REPO_MAX_MAILS` mails go out per pass; the rest are summarized in one last mail, `N more updates in owner/name were not mailed; open https://github.com/owner/name`, and are not retried.
- A failed `gh` or `jq` call skips the whole pass: no mail, no state written, one line on stderr, `status.json` says `ok: false`. The exception is a 404 on a PR's `pulls/<n>` or `/reviews` call (the PR is gone): that PR is skipped, dropped from `pending`, and the pass goes on (T107, resolved).
- Not reported: checks, labels, assignees. A head commit pushed between the first pass and the first inspection of that PR is recorded silently, and so is the reopening of an item that was closed at the first pass; its comments are still mailed.

### Calls per pass

A quiet pass costs 3 calls (the three lists, one call each, one more per 100 results), or 5 when the most recent change was to a PR, because the 60 s overlap keeps re-reading that PR (its pull and its reviews). Each changed PR costs two more calls, at most `2 x REPO_MAX_ITEMS` extra: 23 per pass in the worst case with the defaults. The first pass costs `ceil(open items / 100)`.

## State files

Written next to the other state files when observation is on (see `OBSERVE`). `watch.json` and `status.json` are written to a temporary file and renamed; `events.jsonl` is appended one line at a time. A failure to write any of them never fails a pass.

- `watch.json`, once at start: `v`, `kind` (`pr`, `issue` or `repo`), `repo`, `number` (absent for `repo`), `mailBox`, `delivery`, `intervalSec`, `pid`, `startedAt` (UTC ISO time of the process start, read from `ps`); `jira`, `about`, `role` and `watchId` only when set.
- `status.json`, after every pass, also a failed one: `v`, `ts`, `ok`, `error` (when not ok), `consecutiveFailures`, `intervalSec`, `ended` (`closed` or `merged`, set when the item closed), `exitCode` (added by an `EXIT` trap), `item` (title, url, state, draft, labels, commentCount, review, checks, mergeState, jiraStatus, jiraTitle; PR and issue fill what they fetched; `commentCount` is the comments by others for a PR and all comments for an issue). A failed pass keeps the item of the last good pass. In repo mode `item` is `{title: "owner/name", url: <the repo URL>}`, on the repo's host (the Enterprise host for `HOST/OWNER/REPO`); the item links and the summary mail use that host too.
- `events.jsonl`: one line `{ts, subject, kind, mail}` per mail sent, `mail` being the file name without `.md`.
- Repo mode only, in `state-<repo>-repo/`: `since` (ISO time of GitHub's last seen change; absent means first pass), `base` (the same value on the first pass; an item or comment created after it is new), `items` (one line per item seen: `<pr|issue> <number> <OPEN|CLOSED|MERGED> <head7 or ->`; all open items and the 500 most recently changed closed ones), `seen` (one line `<issue|inline|review> <id>` per comment or review already mailed; the last 5000), `pending` (PR numbers that were over `REPO_MAX_ITEMS`).

## Mail protocol (a dependency)

The script assumes a file-based agent mailbox: each wake mail is a markdown file with a small front-matter header
(`from`, `subject`, `kind: pr-update`, `issue-update` or `repo-update`, `role` when `WATCH_ROLE` is set, and `about` when `MAIL_ABOUT` is set), written to `$MAIL_BOX/tmp/<name>.md` and then renamed into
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
