# pr-watch: PR, issue, whole-repo and mentions watcher that wakes the agent

Polls one PR, one issue (and optionally its Jira ticket) or a whole repository, and writes one wake mail per change, so the agent that owns the PR
hears about every review, comment and check instead of discovering them days later (manual §8).

It mails on: a new head, changed checks, a changed review decision or mergeable state, a changed merge state, new
comments, inline comments and reviews from anyone but you, and unresolved review threads. It does not baseline
what already exists: on the first pass it mails the unresolved threads and the comments newer than your own latest
comment or review ("no reply from you at start"). When the PR is no longer open it mails once and exits.

Issue mode (`ISSUE=<n>`, see "Modes") mails on a changed label or assignee set and on new comments by anyone but you; on the first pass it mails the comments with no reply from you, and when the issue is closed it mails once and exits.

Repo mode (`REPO_WATCH=1`, see "Modes") watches every issue and PR of one repository with a single process: the first pass records what is open and mails nothing, later passes mail what changed (new items, comments, reviews, a new head commit, closed, merged, reopened). Subjects carry the item number and the event, never the title.

The script carries the line `# pr-watch-api: 5` in its first 20 lines, so a tool can tell this version (modes, `WATCH_ROLE` and state files below) from an older one. Marker 5 added the conflict check (`CONFLICT_CHECK`, see "Conflict check"); marker 4 added mentions mode (`MENTIONS_WATCH`) and Jira detection (`JIRA_DETECT`); marker 3 added `WATCH_ROLE` and repo mode; marker 2 added issue mode and the state files.

```bash
MAIL_BOX=~/agent-mail/me REPO=owner/name ISSUE=45 pr-watch.sh   # watch an issue
MAIL_BOX=~/agent-mail/me REPO=owner/name PR=123 pr-watch.sh   # loops every 60 s until the PR closes
MAIL_BOX=~/agent-mail/me REPO=owner/name PR=123 ONCE=1 pr-watch.sh   # one pass, then exit
MAIL_BOX=~/agent-mail/me REPO=owner/name REPO_WATCH=1 INTERVAL=300 pr-watch.sh   # every issue and PR of the repo, never ends by itself
```

Needs `gh` (authenticated), `jq`, `perl`, and bash 3.2 or later, plus `python3` when `JIRA_API_SCRIPT` is set and `git` 2.38 or newer when `CONFLICT_CHECK=1`. Run one watcher per PR or issue you own, in the background. A PR pass makes five `gh` calls (the PR view, three REST comment lists, one page of review threads; more only when threads page); an issue pass makes two. A repo pass is described under "Calls per pass" below.

A failed `gh` or `jq` call skips the whole pass: nothing is mailed, no state is written, and one line goes to stderr (with `ONCE=1` the exit status is 1). A failure therefore never looks like "no comments" and never baselines. Review threads are paged until `hasNextPage` is false; threads whose last comment is yours are not reported.

| Variable | Default | Meaning |
|---|---|---|
| `REPO` | required | `OWNER/REPO`, or `HOST/OWNER/REPO` for GitHub Enterprise (calls then use `--hostname HOST`) |
| `PR` | one of `PR`, `ISSUE`, `REPO_WATCH` | PR number (digits) |
| `ISSUE` | one of `PR`, `ISSUE`, `REPO_WATCH` | Issue number (digits); setting both exits 2 |
| `REPO_WATCH` | unset | `1`: watch the whole repo (repo mode). With `PR` or `ISSUE` it exits 2 ("set PR, ISSUE or REPO_WATCH, only one"); so does `JIRA`; any other value exits 2. `REPO` must then use only letters, digits, `.`, `_`, `-` and `/` |
| `REPO_MAX_MAILS` | `20` | Repo mode: most mails one pass sends (digits, at least 1); the rest are summarized in one last mail |
| `REPO_MAX_ITEMS` | `10` | Repo mode: most changed PRs inspected (two calls each) in one pass (digits, at least 1); the rest wait in `pending` for the next pass |
| `CONFLICT_CHECK` | unset | `1` (repo mode only): trial-merge pairs of open PRs and write `conflicts.json`. Any other value exits 2; without `REPO_WATCH=1` it exits 2 ("CONFLICT_CHECK needs REPO_WATCH=1"). Unset: no call, no file, no validation, behaviour byte for byte as marker 4. See "Conflict check" |
| `CONFLICT_OVERLAP` | unset | `1` (needs `CONFLICT_CHECK=1`, else exits 2): also record pairs that merge cleanly but touch the same files, and write `overlap/*.json` for each |
| `CONFLICT_MAX_PRS` | `50` | Open PRs considered, most recently updated first; the rest are counted in `skippedPrs` (digits, at least 1) |
| `CONFLICT_PAIRS_PER_PASS` | `50` | Trial merges per pass; the rest are queued (digits, at least 1) |
| `CONFLICT_MIRROR_MAX_MB` | `2000` | Cap on the size of `mirror.git` (digits, at least 1) |
| `CONFLICT_FETCH_TIMEOUT` | `300` | Seconds one `git fetch` may take (digits, at least 1; enforced with `perl -e alarm`) |
| `CONFLICT_DIFF_MAX` | `60000` | Bytes of diff per side in an overlap file (digits, at least 1) |
| `CONFLICT_VIEWER_EVERY` | `50` | Passes between `gh api user` lookups of the viewer login (digits, at least 1) |
| `CONFLICT_GC_EVERY` | `50` | Passes between `git gc --prune=now` runs (digits, at least 1) |
| `CONFLICT_REMOTE` | unset | A test seam: an absolute path of the git remote to fetch instead of `https://<host>/<owner>/<repo>.git` (`protocol.file.allow=always` is then passed; without it only `https` is allowed) |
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
| `JIRA_DETECT` | unset | `1`: PR mode with no `JIRA` and a `JIRA_API_SCRIPT`: find the ticket key in the PR, see "Jira detection"; any other value exits 2; ignored in issue, repo and mentions mode |
| `MENTIONS_WATCH` | unset | `1`: mentions mode, see "Mentions mode"; any other value exits 2; with `REPO`, `PR`, `ISSUE`, `REPO_WATCH` or `JIRA` it exits 2 ("MENTIONS_WATCH cannot be combined with ..."). No `MAIL_BOX` is needed |
| `MENTIONS_REASONS` | `mention,review_requested,assign` | Mentions mode: comma list of the notification reasons to record, from `mention`, `review_requested`, `assign`, `team_mention`; anything else (unknown, empty item, space, newline) exits 2 |
| `MENTIONS_SINCE` | unset | Mentions mode: an ISO time `YYYY-MM-DDTHH:MM:SSZ` (else exit 2); nothing older is recorded and the first pass starts there |
| `JIRA_META_EVERY` | `600` | Seconds between reads of the Jira ticket status and title; cached in the state folder, and only read when the state files are on |

Input is checked before anything runs; a bad value exits 2 with a message. Exactly what is checked:

- `REPO`: `OWNER/REPO` or `HOST/OWNER/REPO`; no leading `-`, whitespace, control characters or `..`.
- `PR`, `ISSUE`: digits only (leading zeros are dropped: `007` is `7`).
- `REPO_WATCH`: `1`; not together with `PR`, `ISSUE` or `JIRA`; `REPO_MAX_MAILS` and `REPO_MAX_ITEMS` digits, at least 1.
- `CONFLICT_CHECK`, `CONFLICT_OVERLAP`: empty or `1`; the other `CONFLICT_*` variables are digits, at least 1, checked only when `CONFLICT_CHECK=1`.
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
- **Mentions** (`MENTIONS_WATCH=1`, no `REPO`, `PR`, `ISSUE`, `REPO_WATCH` or `JIRA`): records the account's mentions, review requests and assignments; sends no mail. See "Mentions mode".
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

## Conflict check

`CONFLICT_CHECK=1` with `REPO_WATCH=1` adds a conflict pass after every successful repo pass: it lists the open PRs, fetches them into a local bare repository and trial-merges pairs of PRs that have the same base branch, so the owner learns that two open PRs will conflict before either merges. It never writes to GitHub and never checks anything out. **Its failure never fails the repo pass**: every problem is written to `conflicts.json` as `ok: false` and the repo watch carries on.

- **Each pass**: `git --version` is read; below 2.38 (or no git) the pass writes `conflicts.json` `{ok: false, error: "needs git 2.38 or newer", git: <version>}` and stops, the repo watch carries on. Then `gh api user --jq .login` (the viewer; at the start and every `CONFLICT_VIEWER_EVERY` passes; a failure keeps the last viewer, read from the earlier `conflicts.json` after a restart), then one `gh api --paginate repos/<r>/pulls?state=open&per_page=100`. A failed list writes `ok: false "gh api pulls failed"` and stops.
- **Validation**: a PR is used only when its number is 1 to 9999999, its head is 40 lower-case hex digits and its base ref is 1 to 100 characters of letters, digits and `. _ / + -` with no leading dash or slash, no trailing slash or dot, no `..` or `//`, no component ending in `.lock` and no component starting with a dot. Others are dropped silently. `author` is `user.login` when it is 1 to 39 letters, digits and dashes (no leading dash) with an optional `_shortcode` (a GitHub Enterprise Managed User login such as `jcronquist_pfpt`) and an optional `[bot]` suffix, else absent; `viewer` is validated the same way. Titles and bodies are cut to 200 and 1000 characters with each run of control characters replaced by one space. Values reach git only as separate arguments (after `--`, or as a refspec built from digits and a validated ref), `jq` takes text through `--arg`, `GIT_TERMINAL_PROMPT=0`, `GIT_LITERAL_PATHSPECS=1`, and only `https` (or the `CONFLICT_REMOTE` path) may be fetched. File names with a control character, a leading dash or `..`, or longer than 500 characters are dropped from every list. The credential comes from `gh auth git-credential` (`-c credential.helper`), never from a command line or log line, and a `fetch failed` message has token patterns removed.
- **What is checked**: PRs sorted by `updated_at` (newest first), at most `CONFLICT_MAX_PRS` (the rest are counted in `skippedPrs` and never checked, T193); pairs are the PRs with the same base (stacked PRs on different bases are never compared, T177). A pair is checked when it has no recorded result at the current heads (a new or force-pushed head, a new PR, a pair left in the queue, or an overlap result whose file is missing); pairs with a changed PR go first, then the pairs left in `conflicts/queue` (in the order they were left, pair errors last), then the rest. A `clean` result recorded without `CONFLICT_OVERLAP` is checked again when `CONFLICT_OVERLAP=1` is turned on. At most `CONFLICT_PAIRS_PER_PASS` pairs run a pass, the rest are written to `conflicts/queue` and counted in `queued`; 50 PRs are 1225 pairs, 25 passes, so the first sweep of a large repo takes hours (T181). Drafts are included. An unchanged set causes no fetch and no `merge-tree`; only `git --version`, the ref cleanup, a `du` and the periodic gc run.
- **The trial merge**: `git merge-tree --write-tree -z --name-only --no-messages refs/pr/A refs/pr/B` in the bare mirror: exit 0 clean, 1 conflict (the names after the tree id are the files), anything else is a pair error (one stderr line, the pair stays queued, the pass goes on). With `CONFLICT_OVERLAP=1` a clean pair is `overlap` when `git diff --name-only <merge-base(base, PR)> refs/pr/N` of both PRs share a file, else `disjoint` (recorded as `clean` when `CONFLICT_OVERLAP` is not set, because shared files were not looked at). Every diff carries `--no-ext-diff --no-textconv`. The result is a pairwise check of the two heads against their own merge bases, not against the current base: rebasing may change it (T220).
- **Fetching and refs**: `mirror.git` is made with `git init --bare` and fetches only `+refs/heads/<base>:refs/base/<base>` (a slash in the base becomes `%2F`) and `+refs/pull/<n>/head:refs/pr/<n>`, for the PRs of the pairs about to be checked, in batches of 10 PR refs (the bases go with the first batch), each fetch limited by `CONFLICT_FETCH_TIMEOUT`. A failed fetch (one missing PR ref fails the whole fetch) writes `ok: false "fetch failed: <last stderr line>"`, keeps the old pairs, does not advance `conflicts/prs` and is retried next pass; there is no per-ref retry (T190). A failing pair or fetch is retried on every pass for as long as it fails, with no backoff or count (T192).

### Disk use

The mirror holds the history reachable from the base branches in use and the open PR heads (about one clone of the bases plus the PR heads), nothing else. `CONFLICT_MIRROR_MAX_MB` (default 2000) caps it. Every pass the kit deletes with `git update-ref -d` every `refs/pr/*` and `refs/base/*` that is no longer in the current set (`fetch --prune` does not remove refs we stopped asking for); `git gc --prune=now --quiet` runs every `CONFLICT_GC_EVERY` passes (a gc of merge-tree's loose objects on its own schedule is T189) and at once when `du -sk` finds the mirror over the cap, and **the size is read again after the gc** before `ok: false "mirror over <N> MB"` is written. That state lasts one pass: the next pass retries the cleanup and the size, so it clears itself when the size drops (a closed PR, a raised cap) with no restart. The cap is checked after each fetch batch, so the peak during a fetch can exceed it by at most one batch: 10 PR heads, plus the base branches on the first fetch of a base (their whole history, which can alone exceed the cap) (T191). Removing `mirror.git` frees everything; the next check fetches again.

### Files

In `state-<repo>-repo/`. Only `conflicts.json` and `overlap/` are meant to be read by another program.

| File | Content |
|---|---|
| `conflicts.json` | Written (temporary file, then rename) after every pass that ran, also a failed one. |
| `overlap/<a>-<b>-<aHead7>-<bHead7>.json` | One per overlap pair: `v: 1`, `files`, and for `a` and `b`: `n`, `head`, `title`, `body`, `diff` (`git diff -U5` of the shared files, cut to `CONFLICT_DIFF_MAX` bytes), `truncated`. All PR text is untrusted. Pruned when the pair changes or closes, or `CONFLICT_OVERLAP` is off. |
| `mirror.git/` | The bare repository. |
| `conflicts/prs` | `<n> <head> <base>` per PR of the last full pass. |
| `conflicts/pairs` | One JSON object per checked pair at its heads, clean ones too (`kind`: `conflict`, `overlap`, `disjoint` or `clean`), so a result is not computed again. |
| `conflicts/queue` | `<a>-<b>` per pair waiting, oldest first. |

`conflicts.json` fields and how each is validated by the script (a reader must validate them again):

| Field | Rule |
|---|---|
| `v` | number, `1` |
| `ts` | string, UTC ISO time of the end of the pass |
| `ok` | boolean; `false` when the pass could not run |
| `error` | string, one line, only when `ok` is false: `needs git 2.38 or newer`, `gh api pulls failed`, `jq (pulls) failed`, `jq (pairs) failed`, `git init failed`, `fetch failed: <line>` or `mirror over <N> MB` |
| `git` | string, the `git --version` number; absent when git is missing or its version cannot be parsed |
| `prs` | array of at most `CONFLICT_MAX_PRS`: the considered open PRs, newest update first: `n`, `head` (40 hex), `base` (validated as above), `draft` (only `true`), `author` (login pattern, else absent) |
| `skippedPrs` | number: open PRs left out by `CONFLICT_MAX_PRS` |
| `pairs` | pairs of `kind` `conflict`, or `overlap` with `CONFLICT_OVERLAP=1`: numbers `a` below `b`, `aHead`, `bHead` (40 hex), `files` (array of at most 200 safe names; for a conflict, the conflicted paths), `at` (ISO). Only pairs whose PRs are open at those heads |
| `checked`, `queued` | numbers: pairs checked at the current heads, and pairs waiting (the pair cap, pair errors). A pass that fails before it counts (git too old, list failed) writes the last counting pass's values, so they can be stale |
| `mirrorBytes` | number: `du -sk` of `mirror.git` times 1024 at the last size check; absent when there is no mirror. A pass that fails before the size check writes the last pass's value, so it can be stale |
| `viewer` | string: the token account's login (login pattern); absent when unknown |

### Conflict check: calls per pass

One paginated list call per 100 open PRs, plus `gh api user` once at the start and every `CONFLICT_VIEWER_EVERY` passes: add up to 2 to a quiet repo pass. Git fetches do not count against the REST limit. All `gh` calls are GETs.

## Mentions mode

`MENTIONS_WATCH=1` watches the notifications of the account `gh` is logged in as (`ME`), not a repository. It sends **no mail**, needs no `MAIL_BOX` and creates no mailbox folder; it only appends what it sees to `state-mentions/mentions.jsonl` (under `STATE_DIR`, default `~/.pr-watch`), for another program to read. It never ends by itself, never marks a notification read and never writes to GitHub: every call is a GET, a test fails on any other method.

- **First pass** (no `since` file): with `MENTIONS_SINCE` the pass goes on as below from that time; otherwise one call (`notifications?participating=true&per_page=1`, with headers) sets `since` to GitHub's `Date` header (never the local clock) and nothing is recorded. There is no backfill.
- **A pass**: refreshes the account's organizations when `orgs` is missing or an hour old (`user/orgs`), then reads `notifications?participating=true&all=true&since=<since minus 60 s>&per_page=50` with `--paginate`. `all=true` is needed because a mention already read in the web UI is missing from the default (unread) list. `participating=true` also returns `author`, `comment` and `state_change` items, so the script keeps only `MENTIONS_REASONS`, only subjects of type `PullRequest` or `Issue`, and only those whose `updated_at` is not older than `MENTIONS_SINCE`.
- **Validation**: `subject.url` must be exactly `https://api.github.com/repos/<owner>/<name>/pulls/<n>` (a `PullRequest`) or `.../issues/<n>` (an `Issue`), with a valid owner and name and `n` from 1 to 9999999; `repository.full_name` must equal that owner and name (case-insensitive); `id` is 1 to 20 digits and `updated_at` an ISO time. Anything else is skipped silently. Every value is passed to `jq` with `--arg`, never put in a command line.
- **State written only after a full pass**: lines, then `seen`, then `since` (the largest valid `updated_at` of the response, raised to `MENTIONS_SINCE` when that is later; a far-future `updated_at` would move it ahead with no bound, T147). Any failed call or `jq` error skips the pass: no mention state (`mentions.jsonl`, `seen`, `since`) is written, though the hourly `user/orgs` refresh may already have updated `orgs`; one stderr line, `status.json` says `ok: false`. A 403 or 404 adds "the token needs the notifications or repo scope".
- **Trust**: a mention is `trusted` when its repository is private, or its owner is the account or one of the account's organizations. The account's own public repositories are always trusted; if the organizations were never fetched, other public repositories are untrusted (fails closed; T145, resolved); a failed refresh keeps the old list. `GET /user/orgs` needs the `read:org` scope: a token without it makes the call fail or come back short, and the public repositories of the organizations then count as untrusted. A token with only the `repo` scope was **not checked** (none was at hand, T146); a `repo`-only token is not expected to list organizations.

### `mentions.jsonl`

One compact JSON object per line, appended per pass. When the file passes 1000 lines it is rewritten (temporary file, then rename) to its last 500.

| Field | Rule |
|---|---|
| `v` | `1` |
| `id` | `<notification id>.<epoch seconds of updated_at>`; the notification id is 1 to 20 digits. Also the key of `seen` |
| `ts` | the notification's `updated_at`, `YYYY-MM-DDTHH:MM:SSZ` |
| `reason` | one of the allowed `MENTIONS_REASONS` |
| `kind` | `pr` or `issue` |
| `repo` | `owner/name`, from the validated `subject.url` |
| `number` | 1 to 9999999, from the URL |
| `trusted` | `true` or `false`, as above |
| `title` | optional; `subject.title` with every control character replaced by a space, cut to 200 characters; **untrusted text** |

The reason is one value per thread and GitHub may replace it with a later event, so a mention can be shadowed between two polls and missed (T133). Notifications of organizations with SAML single sign-on are left out until the token is authorized for them (`X-Github-Sso: partial-results`); the script cannot see that header in a normal call, so it does not report it (T134).

### Calls per pass

One call on a quiet account (one more per 50 results), plus one an hour for the organizations. The first pass without `MENTIONS_SINCE` costs one call. Each call counts against the `core` limit of 5000 an hour; the polling interval is yours (`INTERVAL`, an app that supervises it should keep it at 60 s or more, GitHub's `X-Poll-Interval`).

State files in `state-mentions/`: `since`, `seen` (one line `<id>.<epoch>` per recorded mention; the last 2000), `orgs` (first line the epoch of the fetch, then the organization logins in lower case), `mentions.jsonl`, `watch.json` (`kind: mentions`, no `repo`, no `number`, no `mailBox`) and `status.json` (`item` is `{title: "Mentions", url: "https://github.com/notifications"}`). There is no `events.jsonl`.

## State files

Written next to the other state files when observation is on (see `OBSERVE`). `watch.json` and `status.json` are written to a temporary file and renamed; `events.jsonl` is appended one line at a time. A failure to write any of them never fails a pass.

- `watch.json`, once at start: `v`, `kind` (`pr`, `issue`, `repo` or `mentions`), `repo`, `number` (absent for `repo` and `mentions`), `mailBox` (`repo` and `mailBox` are absent for `mentions`), `delivery`, `intervalSec`, `pid`, `startedAt` (UTC ISO time of the process start, read from `ps`); `jira`, `about`, `role` and `watchId` only when set.
- `status.json`, after every pass, also a failed one: `v`, `ts`, `ok`, `error` (when not ok), `consecutiveFailures`, `intervalSec`, `ended` (`closed` or `merged`, set when the item closed), `exitCode` (added by an `EXIT` trap), `item` (title, url, state, draft, labels, commentCount, review, checks, mergeState, jiraStatus, jiraTitle, jiraDetected; PR and issue fill what they fetched; `commentCount` is the comments by others for a PR and all comments for an issue). A failed pass keeps the item of the last good pass. In repo mode `item` is `{title: "owner/name", url: <the repo URL>}`, on the repo's host (the Enterprise host for `HOST/OWNER/REPO`); the item links and the summary mail use that host too.
- `events.jsonl`: one line `{ts, subject, kind, mail}` per mail sent, `mail` being the file name without `.md`.
- Repo mode only, in `state-<repo>-repo/`: `since` (ISO time of GitHub's last seen change; absent means first pass), `base` (the same value on the first pass; an item or comment created after it is new), `items` (one line per item seen: `<pr|issue> <number> <OPEN|CLOSED|MERGED> <head7 or ->`; all open items and the 500 most recently changed closed ones), `seen` (one line `<issue|inline|review> <id>` per comment or review already mailed; the last 5000), `pending` (PR numbers that were over `REPO_MAX_ITEMS`). With `CONFLICT_CHECK=1` also `mirror.git/`, `conflicts.json`, `overlap/` and `conflicts/` (see "Conflict check").

## Mail protocol (a dependency)

The script assumes a file-based agent mailbox: each wake mail is a markdown file with a small front-matter header
(`from`, `subject`, `kind: pr-update`, `issue-update` or `repo-update`, `role` when `WATCH_ROLE` is set, and `about` when `MAIL_ABOUT` is set), written to `$MAIL_BOX/tmp/<name>.md` and then renamed into
`$MAIL_BOX/wake/` (or `ambient/` with `DELIVERY=ambient`) so a reader never sees a half-written file. Something on the other side must watch the delivery directory and
start or resume the agent. Both directories are created if missing. If your setup differs, change `send()`.

Example (the owner's setup, not a default): `MAIL_ROOT=$HOME/agent-mail MAIL_TO=ui-agent MAIL_ABOUT=chat`.

## Jira (optional)

Set `JIRA=KEY-123`, `JIRA_ME="Your Display Name"` (your own comments are ignored) and `JIRA_API_SCRIPT=/path/api.py`
(a script that answers `python3 api.py get <rest path>` with the Jira REST JSON). When `JIRA` or `JIRA_API_SCRIPT`
is unset, the Jira part is skipped (see "Jira detection" for finding the key from the PR). The first pass records existing Jira comments as the baseline. A failing Jira call skips the pass like a failing `gh` call. With the state files on, the ticket status and title are read at most every `JIRA_META_EVERY` seconds and shown in `status.json`.

## Jira detection

`JIRA_DETECT=1` (PR mode only, `JIRA` unset, `JIRA_API_SCRIPT` set; without a script nothing is detected and nothing fails) looks for the ticket key in the PR itself. The `gh pr view --json` field list of the same call gains `body,headRefName` whenever `JIRA_DETECT=1` in PR mode, even if `JIRA` is set or there is no script (harmless extra fields; with `JIRA_DETECT` unset the call is exactly as before; the call count does not change).

- **Candidates**: whole-word matches of `[A-Z][A-Z0-9]{1,9}-[1-9][0-9]{0,6}` in the title, then the branch, then the body, in order of first occurrence, without duplicates. The text only reaches a command line as a matched, validated key, as one argument inside the fixed path `/rest/api/3/issue/<KEY>?fields=summary`.
- **Confirmation**: a candidate counts only after `JIRA_API_SCRIPT get` succeeds for it and returns a `fields` object, which rejects `UTF-8`, `SHA-256` and `ISO-8601`. At most 3 candidates are asked per pass. The first confirmed key in the order above wins.
- **Cache** `jira-detect`: a candidate Jira refused is written as `<KEY> no <epoch>` and asked again after an hour (the script does not tell "no such ticket" from "Jira is down", T175). A failing Jira script never fails the pass and finds nothing; it leaves only these `no` lines, never a key (the cache file is never trimmed, T148).
- **Result**: the key is written to `jira-detected` and to `status.json` as `item.jiraDetected` (never when `JIRA` was given), and is used as `JIRA` from that pass on and from the start of later runs. A key found late is baselined silently like any first Jira pass: existing Jira comments are not mailed. Detection stops once a key is confirmed (T174).
- **Jira calls**: at most 3 per pass, new candidates and hourly retries together; none after a key is confirmed.
- **`jira-detected` is read only with `JIRA_DETECT=1`**: with it unset a leftover file is ignored (no Jira call, no Jira mail, no `item.jiraDetected`), so a key the owner cleared never comes back.
- A PR author can name any Jira key in the PR text; the key is then polled with your Jira credential (T176).

## Dry run

From a checkout of the kit, with the stub `gh` (no GitHub call is made):

```bash
T=$(mktemp -d)
GH=$PWD/tests/stubs/gh REPO=owner/name PR=123 ONCE=1 MAIL_BOX=$T/box STATE_DIR=$T/state \
  bash plugins/self-directed/skills/orchestrate/scripts/pr-watch.sh
ls $T/box/wake $T/state/*
```
