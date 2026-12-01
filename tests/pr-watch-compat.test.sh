#!/bin/bash
# Compatibility guard: pr-watch.sh in PR mode must keep producing the same mails, headers and state files.
# Run: bash tests/pr-watch-compat.test.sh          (compare with tests/golden/pr-watch-pr-mode.txt)
#      RECORD=1 bash tests/pr-watch-compat.test.sh (re-record the golden; only on a script known to be right)
# Bash 3.2 compatible; everything runs in a temp folder against the stub tests/stubs/gh-compat.
HERE="$(cd "$(dirname "$0")" && pwd)"
S=${PRWATCH:-$HERE/../plugins/self-directed/skills/orchestrate/scripts/pr-watch.sh}
GOLDEN=$HERE/golden/pr-watch-pr-mode.txt
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export GH="$HERE/stubs/gh-compat" GH_DIR="$T/gh"; mkdir -p "$GH_DIR"
OUT=$T/transcript.txt; : > "$OUT"

view() { # state head mergeable reviewDecision checks-json mergeState
  printf '{"state":"%s","headRefOid":"%s","mergeable":"%s","reviewDecision":%s,"statusCheckRollup":%s,"url":"https://example.test/o/r/pull/7","mergeStateStatus":"%s"}' "$1" "$2" "$3" "$4" "$5" "$6" > "$GH_DIR/view.json"; }
thread() { # id resolved path login body
  printf '{"id":"%s","isResolved":%s,"path":"%s","comments":{"nodes":[{"author":{"login":"%s"},"body":"%s"}]}}' "$@"; }
tpage() { # file hasNext cursor nodes...
  local f=$1 hn=$2 cur=$3; shift 3; local nodes; nodes=$(IFS=,; echo "$*")
  printf '{"data":{"repository":{"pullRequest":{"reviewThreads":{"pageInfo":{"hasNextPage":%s,"endCursor":"%s"},"nodes":[%s]}}}}}' "$hn" "$cur" "$nodes" > "$GH_DIR/$f"; }
ic() { printf '{"id":%s,"user":{"login":"%s"},"created_at":"%s","body":"%s"}' "$@"; }
arr() { local f=$1; shift; (IFS=,; printf '[%s]' "$*") > "$GH_DIR/$f"; }

base() { # the starting fixture: two comment pages, two thread pages, one failing and one passing check
  rm -f "$GH_DIR"/*.json "$GH_DIR/calls"
  view OPEN abcdef1234567 MERGEABLE null '[{"name":"build","conclusion":"SUCCESS"},{"name":"lint","status":"IN_PROGRESS"}]' CLEAN
  arr issues.1.json "$(ic 1 Rev 2026-01-01T10:00:00Z 'old question')" "$(ic 2 stubme 2026-01-02T10:00:00Z 'my answer')"
  arr issues.2.json "$(ic 3 Rev 2026-01-03T10:00:00Z 'question after my answer?')" "$(ic 4 Other 2026-01-04T10:00:00Z 'line one\nline two')"
  arr pulls.1.json "$(printf '{"id":10,"user":{"login":"Rev"},"created_at":"2026-01-05T10:00:00Z","path":"a.txt","line":3,"body":"inline note"}')"
  arr pulls.2.json
  arr reviews.1.json "$(printf '{"id":20,"user":{"login":"Rev"},"submitted_at":"2026-01-06T10:00:00Z","state":"COMMENTED","body":"review text"}')"
  tpage threads.1.json true C1 "$(thread T1 false a.txt Rev 'thread one')" "$(thread T3 false c.txt stubme 'mine last')"
  tpage threads.2.json false "" "$(thread T2 false b.txt Rev 'thread two')" "$(thread T4 true d.txt Rev 'resolved already')"
}

SEEN=$T/seen; : > "$SEEN"
# step <label> [VAR=val ...]: one ONCE pass in $T/box with state in $T/state; append rc, new mails and state files to the transcript
step() {
  local label=$1; shift
  env PR=7 REPO=o/r ONCE=1 ME=stubme MAIL_BOX="$T/box" STATE_DIR="$T/state" "$@" ${TMO:-} bash "$S" 2>"$T/err"; local rc=$?
  { echo "=== $label: exit $rc"
    echo "--- stderr"; sed 's/^/  /' "$T/err"
    local d f
    for d in wake; do for f in $(ls "${BOXD:-$T/box}/$d" 2>/dev/null | sort); do
      grep -qx "$f" "$SEEN" && continue; echo "$f" >> "$SEEN"
      echo "--- mail ($d)"; cat "${BOXD:-$T/box}/$d/$f"; done; done
    echo "--- tmp entries: $(ls "${BOXD:-$T/box}/tmp" 2>/dev/null | wc -l | tr -d ' ')"
    echo "--- state"
    for f in $(cd "$T/state" 2>/dev/null && find . -type f | sort); do echo "[$f]"; cat "$T/state/$f"; echo "<eof>"; done
  } >> "$OUT"
}
fresh() { rm -rf "$T/box" "$T/root" "$T/state"; : > "$SEEN"; base; }

fresh
step "01 first pass (two comment pages, two thread pages, no reply from you)"
step "02 unchanged"
arr issues.2.json "$(ic 3 Rev 2026-01-03T10:00:00Z 'question after my answer?')" "$(ic 4 Other 2026-01-04T10:00:00Z 'line one\nline two')" "$(ic 5 Rev 2026-01-07T10:00:00Z 'brand new comment')"
step "03 new comment"
arr issues.2.json "$(ic 3 Rev 2026-01-03T10:00:00Z 'question after my answer?')" "$(ic 4 Other 2026-01-04T10:00:00Z 'line one\nline two')" "$(ic 5 Rev 2026-01-07T10:00:00Z 'brand new comment')" "$(ic 6 StubMe 2026-01-08T10:00:00Z 'my reply')"
step "04 reply from ME (not mailed)"
tpage threads.1.json true C1 "$(thread T3 false c.txt stubme 'mine last')"
step "05 thread T1 resolved (not mailed)"
tpage threads.1.json true C1 "$(thread T3 false c.txt stubme 'mine last')" "$(thread T5 false e.txt Rev 'fresh thread')"
step "06 new thread"
view OPEN abcdef1234567 MERGEABLE null '[{"name":"build","conclusion":"FAILURE"},{"name":"lint","status":"IN_PROGRESS"}]' CLEAN
step "07 checks changed"
view OPEN abcdef1234567 MERGEABLE null '[{"name":"build","conclusion":"FAILURE"},{"name":"lint","status":"IN_PROGRESS"}]' BLOCKED
step "08 merge state changed"
view OPEN 9999999aaaaaa CONFLICTING '"APPROVED"' '[{"name":"build","conclusion":"FAILURE"},{"name":"lint","status":"IN_PROGRESS"}]' BLOCKED
step "09 new head, review decision and mergeable changed"
view MERGED 9999999aaaaaa CONFLICTING '"APPROVED"' '[{"name":"build","conclusion":"FAILURE"},{"name":"lint","status":"IN_PROGRESS"}]' BLOCKED
step "10 PR closed: mails once, exits 0"
fresh; GH_MODE=fail step "11 failing gh: skip, no state, exit 1"
fresh; step "12 baseline before a failing pass" ; GH_MODE=fail step "13 failing gh after a baseline: skip"
fresh; BOXD="$T/root/agent" step "14 MAIL_ROOT plus MAIL_TO, MAIL_ABOUT" MAIL_BOX= MAIL_ROOT="$T/root" MAIL_TO=agent MAIL_ABOUT=chat-1
fresh; step "15 GHE style REPO, fractional INTERVAL" REPO=ghe.example.com/o/r INTERVAL=0.5
fresh; step "16 ME from gh api user" ME=
fresh; step "17 no mailbox: exit 2" MAIL_BOX=
view MERGED 9999999aaaaaa MERGEABLE null "[]" CLEAN
TMO="perl -e alarm(20);exec(@ARGV)" step "18 closed PR in loop mode (no ONCE): mails once, exits 0" ONCE= INTERVAL=1

if [ -n "${RECORD:-}" ]; then cp "$OUT" "$GOLDEN"; echo "recorded $GOLDEN ($(wc -l < "$GOLDEN" | tr -d ' ') lines)"; exit 0; fi
if cmp -s "$OUT" "$GOLDEN"; then echo "PASS pr-watch PR-mode golden ($(grep -c '^=== ' "$OUT") steps, $(grep -c '^--- mail' "$OUT") mails)"; exit 0; fi
diff "$GOLDEN" "$OUT" | head -60; echo "FAIL golden differs"; exit 1
