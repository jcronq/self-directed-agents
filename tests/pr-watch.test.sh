#!/bin/bash
# Offline test for pr-watch.sh with a stub gh. Run: bash tests/pr-watch.test.sh
S="$(cd "$(dirname "$0")/.." && pwd)/plugins/self-directed/skills/orchestrate/scripts/pr-watch.sh"
gv=$(git --version 2>/dev/null)
if [[ $gv =~ ([0-9]+)\.([0-9]+) ]] && { [ "${BASH_REMATCH[1]}" -gt 2 ] || { [ "${BASH_REMATCH[1]}" -eq 2 ] && [ "${BASH_REMATCH[2]}" -ge 38 ]; }; }; then :; else
  echo "SKIP: the conflict tests need git 2.38 or newer (found: ${gv:-no git}); nothing was tested"; exit 3
fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; fails=0
cat > "$T/gh" <<'STUB'
#!/bin/bash
# GH_MODE=ok: an open PR with one unanswered comment and one paged thread list; GH_MODE=fail: every call fails
[ "${GH_MODE:-ok}" = fail ] && { echo "stub gh: simulated failure" >&2; exit 1; }
args="$*"; jqf=""; prev=""; for a in "$@"; do [ "$prev" = --jq ] && jqf=$a; prev=$a; done
out() { if [ -n "$jqf" ]; then printf '%s' "$1" | jq -r "$jqf"; else printf '%s' "$1"; fi; }
case "$args" in
  *graphql*) case "$args" in *a=C1*) out '{"data":{"repository":{"pullRequest":{"reviewThreads":{"pageInfo":{"hasNextPage":false},"nodes":[{"id":"T2","isResolved":false,"path":"b","comments":{"nodes":[{"author":{"login":"rev"},"body":"two"}]}}]}}}}}';;
    *) out '{"data":{"repository":{"pullRequest":{"reviewThreads":{"pageInfo":{"hasNextPage":true,"endCursor":"C1"},"nodes":[{"id":"T1","isResolved":false,"path":"a","comments":{"nodes":[{"author":{"login":"rev"},"body":"one"}]}}]}}}}}';; esac;;
  *issues/*/comments*) out '[{"id":1,"user":{"login":"Rev"},"created_at":"2026-01-02T00:00:00Z","body":"question?"}]';;
  *pulls/*/comments*|*pulls/*/reviews*) out '[]';;
  *"pr view"*) out '{"state":"OPEN","headRefOid":"abcdef1234567","mergeable":"MERGEABLE","reviewDecision":null,"statusCheckRollup":[],"url":"u","mergeStateStatus":"CLEAN","title":"t","isDraft":false}';;
  *) echo "stub gh: unhandled $args" >&2; exit 1;;
esac
STUB
chmod +x "$T/gh"
run() { rm -rf "$T/box" "$T/state"; env GH="$T/gh" GH_MODE=$1 PR=1 REPO=o/r ONCE=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" "${@:2}" bash "$S" 2>"$T/err"; rc=$?
  nstate=$(find "$T/state" -type f | wc -l | tr -d ' '); nmail=$(find "$T/box/wake" -type f 2>/dev/null | wc -l | tr -d ' '); }
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1 (rc=$rc state=$nstate mail=$nmail)"; fails=$((fails+1)); fi; }
run fail;  check "failing gh: exit 1, no state, no mail, stderr line" '[ $rc -eq 1 ] && [ $nstate -eq 0 ] && [ $nmail -eq 0 ] && grep -q "skipping this pass" "$T/err"'
run ok;    check "good run: exit 0, state written" '[ $rc -eq 0 ] && [ $nstate -ge 6 ]'
check "good run: unanswered comment and both thread pages mailed at start" 'grep -rq "comments with no reply" "$T/box/wake" && grep -rq "thread T2" "$T/box/wake" && grep -rq "thread T1" "$T/box/wake"'
check "mail has no about line unless MAIL_ABOUT is set" '! grep -rq "^about:" "$T/box/wake"'
run ok MAIL_ABOUT=chat; check "MAIL_ABOUT adds the about line" 'grep -rq "^about: chat" "$T/box/wake"'
env GH="$T/gh" PR=1 REPO=o/r ME=me STATE_DIR="$T/s2" bash "$S" 2>"$T/err"; rc=$?; check "no MAIL_BOX: exit 2 with a clear error" '[ $rc -eq 2 ] && grep -q MAIL_BOX "$T/err"'

# --- api 2: ISSUE mode, validation, DELIVERY, SINGLE, BACKOFF, state files (tests/stubs) ---
K="$(cd "$(dirname "$0")" && pwd)"; G="$K/stubs/gh"; J="$K/stubs/jira-api.py"
fresh() { rm -rf "$T/box" "$T/state" "$T/gh.log" "$T/gh.log.n" "$T/jira.log" "$T/sleeps"; }
mkdir -p "$T/cwd"
go() { (cd "$T/cwd" && perl -e 'alarm 20; exec @ARGV' env GH="$G" GH_LOG="$T/gh.log" JIRA_LOG="$T/jira.log" REPO=o/r ONCE=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" "$@" bash "$S" 2>"$T/err" >"$T/out"); rc=$?
  nmail=$(find "$T/box/wake" -type f 2>/dev/null | wc -l | tr -d ' '); ncalls=0; [ -f "$T/gh.log" ] && ncalls=$(wc -l < "$T/gh.log" | tr -d ' '); }
SD="$T/state/state-o_r-1"; ID="$T/state/state-o_r-issue-7"
check "marker: pr-watch-api: 5 in the first 20 lines" 'head -20 "$S" | grep -q "^# pr-watch-api: 5$"'
fresh; go PR=1 ISSUE=7;  check "ISSUE and PR together: exit 2" '[ $rc -eq 2 ] && [ $nmail -eq 0 ]'
fresh; go PR=1 REPO=-x/y; check "REPO with a leading dash: exit 2 with a message" '[ $rc -eq 2 ] && grep -q "REPO" "$T/err"'
for bad in 'o/r r' 'o/../r' 'o' 'o//r' 'a/b/c/d' "o/r$(printf '\t')x" "o/r$(printf '\001')"; do
  fresh; go PR=1 REPO="$bad"; check "unsafe REPO rejected: $(printf '%s' "$bad" | tr -c '[:print:]' '?')" '[ $rc -eq 2 ] && grep -q "REPO" "$T/err"'; done
for bad in abc '1 2' -1 '1;x' 0x1 ''; do fresh; go PR="$bad"; check "unsafe PR rejected: '$bad'" '[ $rc -eq 2 ]'; done
for bad in abc '1 2' -1; do fresh; go PR= ISSUE="$bad"; check "unsafe ISSUE rejected: '$bad'" '[ $rc -eq 2 ] && grep -q "ISSUE" "$T/err"'; done
for bad in 'A/B-1' -A 'A B' 'A..B'; do fresh; go PR=1 JIRA="$bad"; check "unsafe JIRA rejected: '$bad'" '[ $rc -eq 2 ] && grep -q "JIRA" "$T/err"'; done
for bad in 0 0.0 abc -1 1. .5 '1 2' 1e3; do fresh; go PR=1 INTERVAL="$bad"; check "bad INTERVAL rejected: '$bad'" '[ $rc -eq 2 ] && grep -q "INTERVAL" "$T/err"'; done
fresh; go PR=1 DELIVERY=steer; check "DELIVERY=steer rejected" '[ $rc -eq 2 ] && grep -q "DELIVERY" "$T/err"'
fresh; go PR=1 INTERVAL=0.5; check "INTERVAL=0.5 accepted" '[ $rc -eq 0 ]'
fresh; go PR=1 REPO=jcronquist_pfpt/agent-testing-ui; check "REPO with an EMU owner (_shortcode) accepted; the state folder keeps the underscore" '[ $rc -eq 0 ] && [ -d "$T/state/state-jcronquist_pfpt_agent-testing-ui-1" ] && grep -q "repos/jcronquist_pfpt/agent-testing-ui/" "$T/gh.log"'
fresh; go PR=1 REPO=ghe.example.com/o/r; check "HOST/OWNER/REPO accepted; calls use --hostname and OWNER/REPO" '[ $rc -eq 0 ] && grep -q -- "--hostname ghe.example.com" "$T/gh.log" && grep -q "repos/o/r/" "$T/gh.log" && [ -d "$T/state/state-ghe.example.com_o_r-1" ]'
fresh; go PR=1 JIRA=ABC-1; check "valid JIRA key accepted" '[ $rc -eq 0 ]'

fresh; go PR=1; check "PR pass: at most five gh calls" '[ $rc -eq 0 ] && [ "$ncalls" -le 5 ] && [ "$ncalls" -ge 1 ]'
check "PR pass: no state files beyond the old set unless asked" '[ ! -e "$SD/watch.json" ] && [ ! -e "$SD/status.json" ] && [ ! -e "$SD/events.jsonl" ]'
fresh; go PR=1 GH_PLAN=o; go PR=1 GH_PLAN=o; check "PR: second pass with nothing new mails nothing more" '[ $nmail -eq 1 ]'
fresh; go PR=1; go PR=1 GH_ISSUE_COMMENTS='[{"id":2,"user":{"login":"Rev"},"created_at":"2026-01-03T00:00:00Z","body":"another"}]'
check "PR: a new comment mails once" '[ $(grep -rl "new comment or review" "$T/box/wake" | wc -l) -eq 1 ]'
fresh; go PR=1 GH_PLAN=c; check "PR: closed mails once and exits 0" '[ $rc -eq 0 ] && grep -rq "PR 1 is CLOSED" "$T/box/wake"'
fresh; go PR=1 GH_PLAN=c OBSERVE=1; check "PR closed: status.json ended=closed, exitCode 0" '[ "$(jq -r .ended "$SD/status.json")" = closed ] && [ "$(jq -r .exitCode "$SD/status.json")" = 0 ]'
fresh; go PR=1 GH_PLAN=m OBSERVE=1; check "PR merged: status.json ended=merged" '[ "$(jq -r .ended "$SD/status.json")" = merged ]'

fresh; go ISSUE=7; check "ISSUE first pass: exit 0, baselines, mails the unanswered comment" '[ $rc -eq 0 ] && grep -rq "Issue 7: comments with no reply" "$T/box/wake" && [ -d "$ID" ] && [ -f "$ID/comments" ]'
check "ISSUE mail header: kind issue-update" 'grep -rq "^kind: issue-update" "$T/box/wake" && ! grep -rq "^kind: pr-update" "$T/box/wake"'
check "ISSUE pass: at most three gh calls" '[ "$ncalls" -le 3 ]'
fresh; go ISSUE=7; go ISSUE=7; check "ISSUE: a second identical pass mails nothing" '[ $nmail -eq 1 ]'
fresh; go ISSUE=7; go ISSUE=7 GH_ISSUE_COMMENTS='[{"id":2,"user":{"login":"Rev"},"created_at":"2026-01-03T00:00:00Z","body":"again"}]'
check "ISSUE: a new comment mails once" '[ $(grep -rl "Issue 7: new comment" "$T/box/wake" | wc -l) -eq 1 ]'
fresh; go ISSUE=7; go ISSUE=7 GH_LABELS='[{"name":"bug"}]'; check "ISSUE: a label change mails once" '[ $(grep -rl "Issue 7: labels changed" "$T/box/wake" | wc -l) -eq 1 ]'
fresh; go ISSUE=7; go ISSUE=7 GH_ASSIGNEES='[{"login":"pat"}]'; check "ISSUE: an assignee change mails once" '[ $(grep -rl "Issue 7: assignees changed" "$T/box/wake" | wc -l) -eq 1 ]'
fresh; go ISSUE=7 GH_PLAN=c; check "ISSUE closed: mails once, exit 0, status ended=closed" '[ $rc -eq 0 ] && [ $(grep -rl "Issue 7 is CLOSED" "$T/box/wake" | wc -l) -eq 1 ] && [ "$(jq -r .ended "$ID/status.json")" = closed ]'
fresh; go ISSUE=7 GH_PLAN=f; check "ISSUE failing gh: exit 1, no mail, state files only status and watch" '[ $rc -eq 1 ] && [ $nmail -eq 0 ] && [ ! -f "$ID/comments" ]'

fresh; go PR=1 DELIVERY=ambient; check "DELIVERY=ambient writes into ambient/ and not wake/" '[ -d "$T/box/ambient" ] && [ $(find "$T/box/ambient" -type f | wc -l) -ge 1 ] && [ $nmail -eq 0 ]'

fresh; go PR=1 OBSERVE=1 GH_PLAN=f; check "failed pass: status.json is valid JSON with ok false, failures 1, exitCode 1" 'jq -e ".ok==false and .consecutiveFailures==1 and .exitCode==1 and .v==1 and (.error|length>0)" "$SD/status.json" >/dev/null'
check "watch.json written at start: kind, repo, number, pid, startedAt, delivery, intervalSec" 'jq -e ".v==1 and .kind==\"pr\" and .repo==\"o/r\" and .number==1 and (.pid|type==\"number\") and (.startedAt|test(\"^[0-9]{4}-\")) and .delivery==\"wake\" and .intervalSec==60 and (.mailBox|length>0)" "$SD/watch.json" >/dev/null'
fresh; go PR=1 WATCH_ID=w1 ISSUE=; check "WATCH_ID alone enables the files and lands in watch.json" '[ "$(jq -r .watchId "$SD/watch.json")" = w1 ] && [ -f "$SD/status.json" ]'
fresh; go PR=1 OBSERVE=1 GH_CHECKS='[{"name":"a","conclusion":"SUCCESS","status":"COMPLETED"}]' JIRA=KK-1 JIRA_API_SCRIPT="$J" JIRA_ME=Me
check "status.json item: title, draft, state, checks, mergeState, Jira status and title" 'jq -e ".ok and .item.title==\"A PR\" and .item.draft==true and .item.state==\"OPEN\" and .item.checks==\"passing\" and .item.mergeState==\"CLEAN\" and .item.jiraStatus==\"In Review\" and .item.jiraTitle==\"Fix the thing\"" "$SD/status.json" >/dev/null'
check "events.jsonl: one line per mail, with ts, subject, kind, mail" '[ $(wc -l < "$SD/events.jsonl" | tr -d " ") -eq $(find "$T/box/wake" -type f | wc -l | tr -d " ") ] && [ $(wc -l < "$SD/events.jsonl" | tr -d " ") -ge 1 ] && jq -e "has(\"ts\") and has(\"subject\") and .kind==\"pr-update\" and (.mail|test(\"pr-watch\"))" "$SD/events.jsonl" >/dev/null'
fresh; go PR=1 OBSERVE=1 JIRA=KK-1 JIRA_API_SCRIPT="$J"; go PR=1 OBSERVE=1 JIRA=KK-1 JIRA_API_SCRIPT="$J"
check "Jira metadata is cached: one meta read across two passes" '[ $(grep -c "fields=" "$T/jira.log") -eq 1 ]'
go PR=1 OBSERVE=1 JIRA=KK-1 JIRA_API_SCRIPT="$J" JIRA_META_EVERY=0; check "JIRA_META_EVERY=0 refreshes on every pass" '[ $(grep -c "fields=" "$T/jira.log") -eq 2 ]'
fresh; go PR=1 OBSERVE=1 JIRA=KK-1 JIRA_API_SCRIPT="$J" JIRA_FAIL=1; check "Jira failure skips the pass (exit 1) and status.json says ok false" '[ $rc -eq 1 ] && jq -e ".ok==false" "$SD/status.json" >/dev/null'

mkdir -p "$T/bin"; printf '#!/bin/bash\necho "$1" >> "$SLEEPS"\n' > "$T/bin/sleep"; chmod +x "$T/bin/sleep"
loop() { fresh; env PATH="$T/bin:$PATH" SLEEPS="$T/sleeps" GH="$G" GH_LOG="$T/gh.log" REPO=o/r PR=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" "$@" bash "$S" 2>/dev/null >/dev/null; rc=$?; slept=$(tr '\n' ' ' < "$T/sleeps" 2>/dev/null); }
loop INTERVAL=1 BACKOFF=1 GH_PLAN="f f o f c"; check "BACKOFF=1: sleep doubles per failure and resets on success (got: $slept)" '[ $rc -eq 0 ] && [ "$slept" = "2 4 1 2 " ]'
loop INTERVAL=1 GH_PLAN="f f o f c"; check "no BACKOFF: the sleep stays INTERVAL (got: $slept)" '[ "$slept" = "1 1 1 1 " ]'
loop INTERVAL=600 BACKOFF=1 GH_PLAN="f c"; check "BACKOFF caps the sleep at 900 (got: $slept)" '[ "$slept" = "900 " ]'
loop INTERVAL=0.5 BACKOFF=1 GH_PLAN="f c"; check "BACKOFF with a fractional INTERVAL (got: $slept)" '[ "$slept" = "1 " ]'

fresh; mkdir -p "$SD"
( cd "$T/cwd" && exec env GH="$G" GH_LOG="$T/gh.log" GH_PLAN=o REPO=o/r PR=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" SINGLE=1 INTERVAL=30 bash "$S" >/dev/null 2>&1 ) & BG=$!
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -f "$SD/status.json" ] && break; sleep 0.5; done
go PR=1 SINGLE=1 ONCE=; check "SINGLE=1: a second start exits 3 while the first lives" '[ $rc -eq 3 ] && grep -q "already" "$T/err"'
go PR=1 ONCE=1;         check "without SINGLE a second start is allowed" '[ $rc -eq 0 ]'
cp "$SD/watch.json" "$T/watch.live"
jq --arg s 2000-01-01T00:00:00Z '.startedAt=$s' "$T/watch.live" > "$SD/watch.json"
go PR=1 SINGLE=1; check "SINGLE=1: same pid but a different start time is stale and does not block" '[ $rc -eq 0 ]'
pkill -P $BG 2>/dev/null; kill $BG 2>/dev/null; wait $BG 2>/dev/null
fresh; mkdir -p "$SD"; jq -n '{v:1,kind:"pr",pid:99999999,startedAt:"2026-01-01T00:00:00Z"}' > "$SD/watch.json"
go PR=1 SINGLE=1; check "SINGLE=1: a dead pid in watch.json does not block" '[ $rc -eq 0 ]'


# --- review round: GHE ME, paged issue comments, leading zeros, SINGLE race, header injection, JIRA key ---
fresh; go PR=1 REPO=ghe.example.com/o/r ME=; check "GHE: the ME lookup (api user) carries --hostname" '[ $rc -eq 0 ] && grep -q -- "api --hostname ghe.example.com user" "$T/gh.log"'
fresh; go ISSUE=7 GH_ISSUE_COMMENTS='[{"id":1,"user":{"login":"Rev"},"created_at":"2026-01-02T00:00:00Z","body":"a"}][{"id":2,"user":{"login":"Rev"},"created_at":"2026-01-03T00:00:00Z","body":"b"}]'
check "ISSUE with two comment pages: item.commentCount is 2 and the item is kept" 'jq -e ".item.commentCount==2 and .item.title==\"An issue\"" "$ID/status.json" >/dev/null'
fresh; go PR=007 OBSERVE=1; check "PR=007 is normalised: state folder state-o_r-7, watch.json number 7" '[ -d "$T/state/state-o_r-7" ] && [ ! -d "$T/state/state-o_r-007" ] && [ "$(jq -r .number "$T/state/state-o_r-7/watch.json")" = 7 ]'
fresh; go ISSUE=007; check "ISSUE=007 is normalised: state folder state-o_r-issue-7" '[ -d "$T/state/state-o_r-issue-7" ] && [ ! -d "$T/state/state-o_r-issue-007" ]'
NL=$(printf 'a\nb')
fresh; go PR=1 MAIL_ABOUT="$NL"; check "MAIL_ABOUT with a newline: exit 2" '[ $rc -eq 2 ] && grep -q MAIL_ABOUT "$T/err" && [ $nmail -eq 0 ]'
fresh; go PR=1 MAIL_ABOUT="$(printf 'a\001b')"; check "MAIL_ABOUT with a control character: exit 2" '[ $rc -eq 2 ] && grep -q MAIL_ABOUT "$T/err"'
for bad in 'a/b' '..' 'a b' "$(printf 'a\tb')"; do
  fresh; go PR=1 MAIL_BOX= MAIL_ROOT="$T/root" MAIL_TO="$bad"; check "unsafe MAIL_TO rejected: $(printf '%s' "$bad" | tr -c '[:print:]' '?')" '[ $rc -eq 2 ] && grep -q MAIL_TO "$T/err"'; done
fresh; go PR=1 MAIL_BOX= MAIL_ROOT="$T/root" MAIL_TO=ui-agent; check "valid MAIL_ROOT and MAIL_TO accepted" '[ $rc -eq 0 ] && [ -d "$T/root/ui-agent/wake" ]'
fresh; go PR=1 MAIL_BOX=rel/box; check "relative MAIL_BOX rejected" '[ $rc -eq 2 ] && grep -q MAIL_BOX "$T/err"'
fresh; go PR=1 MAIL_BOX="$T/box$(printf '\001')"; check "MAIL_BOX with a control character rejected" '[ $rc -eq 2 ] && grep -q MAIL_BOX "$T/err"'
fresh; go PR=1 STATE_DIR=rel/state; check "relative STATE_DIR rejected" '[ $rc -eq 2 ] && grep -q STATE_DIR "$T/err"'
fresh; go PR=1 STATE_DIR="$T/state${NL}x"; check "STATE_DIR with a newline rejected" '[ $rc -eq 2 ] && grep -q STATE_DIR "$T/err"'
for bad in 'abc-1' 'A-1' 'ABC-1x' 'ABC-1?x=1' 'ABC' 'ABC-' 'AB.C-1'; do fresh; go PR=1 JIRA="$bad"; check "JIRA must be a key: '$bad' rejected" '[ $rc -eq 2 ] && grep -q JIRA "$T/err"'; done
fresh; go PR=1 JIRA=AB_C2-12; check "JIRA key with digits and underscore accepted" '[ $rc -eq 0 ]'
for round in 1 2 3; do
  fresh; mkdir -p "$SD"; rm -f "$T/rc.a" "$T/rc.b"
  for who in a b; do ( cd "$T/cwd" && env GH="$G" GH_PLAN=o REPO=o/r PR=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" SINGLE=1 INTERVAL=30 perl -e 'alarm 40; exec @ARGV' bash "$S" >/dev/null 2>&1; echo $? > "$T/rc.$who" ) & done
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do { [ -f "$T/rc.a" ] || [ -f "$T/rc.b" ]; } && break; sleep 0.5; done; sleep 1
  nrc=$(ls "$T"/rc.? 2>/dev/null | wc -l | tr -d ' '); codes=$(cat "$T"/rc.? 2>/dev/null | tr -d '\n')
  check "SINGLE race round $round: exactly one of two simultaneous starts exits 3 (got: $nrc exited, codes '$codes')" '[ "$nrc" = 1 ] && [ "$codes" = 3 ]'
  for p in $(jq -r .pid "$SD/watch.json" 2>/dev/null); do pkill -P $p 2>/dev/null; kill $p 2>/dev/null; done; wait
  check "SINGLE lock is gone after the winner starts" '[ ! -d "$SD/watch.lock" ]'
done

# --- api 3: WATCH_ROLE header ---
fresh; go PR=1; check "WATCH_ROLE unset: no role line in the mail and no role in watch.json" '[ $rc -eq 0 ] && [ $nmail -ge 1 ] && ! grep -rq "^role:" "$T/box/wake"'
fresh; go PR=1 OBSERVE=1 WATCH_ROLE=; check "WATCH_ROLE empty: no role line, no role in watch.json" '! grep -rq "^role:" "$T/box/wake" && jq -e "has(\"role\")|not" "$SD/watch.json" >/dev/null'
for role in review contribute; do
  fresh; go PR=1 OBSERVE=1 MAIL_ABOUT=chat WATCH_ROLE=$role
  f=$(find "$T/box/wake" -type f | head -1)
  check "WATCH_ROLE=$role: role line after kind and before about" '[ "$(sed -n "4,6p" "$f" | tr "\n" "|")" = "kind: pr-update|role: '$role'|about: chat|" ]'
  check "WATCH_ROLE=$role: every mail carries it and watch.json has it" '[ $(grep -rl "^role: '$role'$" "$T/box/wake" | wc -l | tr -d " ") -eq $nmail ] && [ "$(jq -r .role "$SD/watch.json")" = '$role' ]'
done
fresh; go ISSUE=7 WATCH_ROLE=contribute; check "WATCH_ROLE on an issue watch: role line, kind issue-update" 'grep -rq "^role: contribute$" "$T/box/wake" && grep -rq "^kind: issue-update" "$T/box/wake"'
for bad in "review
contribute" admin "review " Review "contribute
from: x"; do
  fresh; go PR=1 WATCH_ROLE="$bad"; check "bad WATCH_ROLE rejected: $(printf '%s' "$bad" | tr -c '[:print:]' '?')" '[ $rc -eq 2 ] && grep -q "WATCH_ROLE" "$T/err" && [ $nmail -eq 0 ]'; done

# --- api 3: REPO_WATCH mode (stub gh with fixture directories, tests/stubs/repo-fixtures) ---
RF="$K/stubs/repo-fixtures"; RD="$T/state/state-o_r-repo"; BASE=2026-02-02T10:00:00Z
fx() { rm -rf "$T/fx"; mkdir -p "$T/fx"; cp -R "$RF/base/." "$T/fx/"; for o in "$@"; do cp -R "$RF/$o/." "$T/fx/"; done; }
rgo() { go REPO_WATCH=1 GH_FIXTURES="$T/fx" "$@"; }
pass() { rm -f "$T/gh.log"; rgo "$@"; }
subj() { grep -h '^subject:' "$T"/box/wake/* 2>/dev/null | sed 's/^subject: //' | sort | tr '\n' '|'; }
snap() { (cd "$RD" && for f in items seen pending since base; do cat "$f" 2>/dev/null; echo "--$f"; done | cksum); }
nsub() { grep -h '^subject:' "$T"/box/wake/* 2>/dev/null | grep -c "$1"; }
fx; fresh; pass
check "repo first pass: exit 0, no mail, one list call with --paginate" '[ $rc -eq 0 ] && [ $nmail -eq 0 ] && [ $ncalls -eq 1 ] && grep -q -- "--paginate" "$T/gh.log" && grep -q "issues?state=open" "$T/gh.log"'
check "repo first pass: items, base and since written; since is the largest updated_at, not the clock" '[ "$(cat "$RD/items")" = "issue 1 OPEN -
pr 2 OPEN -" ] && [ "$(cat "$RD/base")" = $BASE ] && [ "$(cat "$RD/since")" = $BASE ]'
check "repo first pass: watch.json kind repo without number, status.json item and no ended" 'jq -e ".kind==\"repo\" and (has(\"number\")|not) and .repo==\"o/r\"" "$RD/watch.json" >/dev/null && jq -e ".ok and .item.title==\"o/r\" and .item.url==\"https://github.com/o/r\" and (has(\"ended\")|not)" "$RD/status.json" >/dev/null'
fx empty; fresh; pass GH_DATE="Tue, 01 Dec 2026 14:59:19 GMT"; check "repo first pass on an empty repo: since comes from the Date header" '[ $rc -eq 0 ] && [ $nmail -eq 0 ] && [ "$(cat "$RD/since")" = 2026-12-01T14:59:19Z ]'
fx; fresh; pass; pass; check "repo: a second pass with nothing new mails nothing, the lists cost three calls, since unchanged, window is since minus 60 s" '[ $nmail -eq 0 ] && [ $ncalls -ge 3 ] && [ "$(grep -c "^api --paginate repos/o/r/\(issues\|issues/comments\|pulls/comments\)?" "$T/gh.log")" -eq 3 ] && [ "$(cat "$RD/since")" = $BASE ] && grep -q "since=2026-02-02T09:59:00Z" "$T/gh.log"'
fx new; pass
check "repo: a new PR and a new issue give one mail each; subjects carry the number, never the title" '[ $nmail -eq 2 ] && [ "$(subj)" = "\"o/r #5: new issue\"|\"o/r #6: new PR\"|" ] && ! grep -rh "^subject:" "$T/box/wake" | grep -q "A new"'
check "repo: new item mail is repo-update, body starts with the URL then the title" 'f=$(grep -rl "#6: new PR" "$T/box/wake"); grep -q "^kind: repo-update$" "$f" && [ "$(sed -n 6p "$f")" = "https://github.com/o/r/pull/6" ] && [ "$(sed -n 7p "$f")" = "Title: A new PR" ]'
check "repo: the first pass already recorded the old items, so only the two new ones are mailed (the old issue comment is not)" '! grep -rq "before the watch began" "$T/box/wake"'
fx; fresh; pass; fx comment; pass
check "repo: a comment on an existing open issue gives one mail with the single-watch line" '[ $nmail -eq 1 ] && [ "$(subj)" = "\"o/r #1: new comment\"|" ] && grep -rq "^issue 101 Rev 2026-02-03T09:00:00Z: Please add a test. Second line.$" "$T/box/wake"'
pass; check "repo: the overlap (same comment returned again) does not duplicate a mail (seen)" '[ $nmail -eq 1 ] && grep -q "^issue 101$" "$RD/seen"'
fx; fresh; pass; fx mine; pass; check "repo: a comment by ME is not mailed" '[ $nmail -eq 0 ]'
fx; fresh; pass; fx edited; pass; check "repo: an old comment edited after the baseline is not mailed as new" '[ $nmail -eq 0 ]'
fx; fresh; pass; fx inline; pass; check "repo: an inline comment on a PR gives one mail; the PR is inspected (5 calls)" '[ $nmail -eq 1 ] && [ "$(subj)" = "\"o/r #2: new comment\"|" ] && grep -rq "^inline 201 Rev 2026-02-03T09:00:00Z a.go:7: Rename this.$" "$T/box/wake" && [ $ncalls -eq 5 ]'
fx; fresh; pass; fx review; pass; check "repo: a review gives one mail" '[ $nmail -eq 1 ] && [ "$(subj)" = "\"o/r #2: new review\"|" ] && grep -rq "^review 301 Rev 2026-02-03T08:59:59Z APPROVED: Looks good$" "$T/box/wake"'
fx; fresh; pass; fx closed; pass; check "repo: a closed issue gives one mail" '[ "$(subj)" = "\"o/r #1: closed\"|" ]'
fx reopened; pass; check "repo: a reopened issue gives one more mail" '[ $nmail -eq 2 ] && [ $(nsub "#1: reopened") -eq 1 ]'
fx; fresh; pass; fx merged; pass; check "repo: a merged PR gives one mail (merged, not closed)" '[ "$(subj)" = "\"o/r #2: merged\"|" ]'
fx; fresh; pass; fx inline; pass; check "repo: the recorded head of - is filled silently when the PR is first inspected" '[ "$(sed -n 2p "$RD/items")" = "pr 2 OPEN aaaaaaa" ]'
fx commit; pass; check "repo: a head that differs from a recorded one gives one new commit mail" '[ $nmail -eq 2 ] && [ $(nsub "#2: new commit") -eq 1 ] && [ "$(sed -n 2p "$RD/items")" = "pr 2 OPEN bbbbbbb" ]'
fx; fresh; pass; fx oldclosed; pass; check "repo: an old closed item commented on gives a comment mail and no new mail" '[ $nmail -eq 1 ] && [ "$(subj)" = "\"o/r #3: new comment\"|" ]'
fx; fresh; pass; fx paged; rm "$T/fx/issues.json"; pass; check "repo: three pages of issues are all processed (the pages need --paginate)" '[ $nmail -eq 3 ] && [ $(nsub "new issue") -eq 3 ]'
fx; fresh; pass; fx twoprs; pass REPO_MAX_ITEMS=2; check "repo: REPO_MAX_ITEMS=2 inspects two changed PRs (the overlap one counts) and defers the third to pending" '[ $nmail -eq 1 ] && [ "$(subj)" = "\"o/r #7: new PR\"|" ] && [ "$(cat "$RD/pending")" = 8 ] && [ $ncalls -eq 7 ]'
pass REPO_MAX_ITEMS=2; check "repo: a later pass handles the pending PR" '[ $nmail -eq 2 ] && [ $(nsub "#8: new PR") -eq 1 ] && [ ! -s "$RD/pending" ]'
fx; fresh; pass; fx burst; pass REPO_MAX_MAILS=2; check "repo: REPO_MAX_MAILS=2 sends two mails and one summary of the rest" '[ $nmail -eq 3 ] && grep -rq "^3 more updates in o/r were not mailed; open https://github.com/o/r$" "$T/box/wake"'
pass REPO_MAX_MAILS=2; check "repo: the overflow is recorded, not retried" '[ $nmail -eq 3 ]'
for failing in issues icomments pcomments pull reviews; do
  fx; fresh; pass; fx new inline review; before=$(snap); pass GH_FAIL=$failing
  check "repo: failing $failing call: exit 1, no mail, state unchanged, failed status.json" '[ $rc -eq 1 ] && [ $nmail -eq 0 ] && [ "$(snap)" = "$before" ] && jq -e ".ok==false and .consecutiveFailures==1 and (.error|length>0)" "$RD/status.json" >/dev/null && grep -q "skipping this pass" "$T/err"'
done
fx; fresh; pass; fx new inline review; pass GH_FAIL=icomments; pass; check "repo: after a failed pass the same changes are mailed on the next good pass" '[ $nmail -eq 2 ] && [ $(nsub "#2: new comment") -eq 1 ] && [ $(nsub "#2: new review") -eq 1 ]'
for gone in pull8 reviews8; do
  fx; fresh; pass; fx twoprs; pass REPO_MAX_ITEMS=2
  printf '[{"id":150,"issue_url":"https://api.github.com/repos/o/r/issues/1","user":{"login":"Rev"},"created_at":"2026-02-03T12:00:00Z","updated_at":"2026-02-03T12:00:00Z","body":"after the 404"}]\n' > "$T/fx/issue-comments.json"
  pass GH_404=$gone
  check "repo: a 404 on $gone drops the PR from pending, the pass succeeds and other items are mailed (T107)" '[ $rc -eq 0 ] && [ ! -s "$RD/pending" ] && [ $nmail -eq 2 ] && [ $(nsub "#1: new comment") -eq 1 ] && jq -e ".ok" "$RD/status.json" >/dev/null'
done
fx; fresh; pass; fx twoprs; pass REPO_MAX_ITEMS=2; pass GH_FAIL=pull; check "repo: a non-404 failure on a pending PR still fails the pass and keeps it pending" '[ $rc -eq 1 ] && [ "$(cat "$RD/pending")" = 8 ]'
fx; fresh; pass PR=1;      check "repo: PR with REPO_WATCH exits 2" '[ $rc -eq 2 ] && grep -q "only one" "$T/err" && [ $ncalls -eq 0 ]'
fx; fresh; pass ISSUE=7;   check "repo: ISSUE with REPO_WATCH exits 2" '[ $rc -eq 2 ] && grep -q "only one" "$T/err"'
fx; fresh; pass JIRA=ABC-1; check "repo: JIRA with REPO_WATCH exits 2" '[ $rc -eq 2 ] && grep -q "JIRA" "$T/err"'
for bad in abc 0 -1 '1 2' 1.5; do
  fx; fresh; pass REPO_MAX_MAILS="$bad"; check "repo: bad REPO_MAX_MAILS rejected: '$bad'" '[ $rc -eq 2 ] && grep -q REPO_MAX_MAILS "$T/err"'
  fx; fresh; pass REPO_MAX_ITEMS="$bad"; check "repo: bad REPO_MAX_ITEMS rejected: '$bad'" '[ $rc -eq 2 ] && grep -q REPO_MAX_ITEMS "$T/err"'
done
fx; fresh; pass REPO_WATCH=2; check "REPO_WATCH other than 1 exits 2" '[ $rc -eq 2 ] && grep -q REPO_WATCH "$T/err"'
fx; fresh; pass REPO='o/r"x'; check "repo: a REPO with a quote exits 2" '[ $rc -eq 2 ]'
fx hostile; fresh; fx; pass; fx hostile; pass; f=$(grep -rl "#9: new issue" "$T/box/wake")
check "repo: a hostile title is in the body only, as one line; the front matter stays four lines" '[ $nmail -eq 1 ] && [ "$(grep -c "^---$" "$f")" -eq 2 ] && [ "$(grep -c "^from:" "$f")" -eq 1 ] && ! grep -q "^subject:.*He said" "$f" && grep -q "^Title: He said \"hi\" --- from: attacker$" "$f"'
fx; fresh; pass WATCH_ROLE=contribute; fx comment; pass WATCH_ROLE=contribute MAIL_ABOUT=chat; f=$(find "$T/box/wake" -type f | head -1)
check "repo mail: role line after kind and before about" '[ "$(sed -n "4,6p" "$f" | tr "\n" "|")" = "kind: repo-update|role: contribute|about: chat|" ] && [ "$(jq -r .role "$RD/watch.json")" = contribute ]'
check "repo: events.jsonl has one repo-update line per mail" '[ $(wc -l < "$RD/events.jsonl" | tr -d " ") -eq $nmail ] && jq -e ".kind==\"repo-update\"" "$RD/events.jsonl" >/dev/null'
mkdir -p "$T/skew"; printf '#!/bin/bash\nif [ "$*" = "-u +%%Y-%%m-%%dT%%H:%%M:%%SZ" ]; then exec perl -MPOSIX=strftime -e '"'"'print strftime("%%Y-%%m-%%dT%%H:%%M:%%SZ", gmtime(time+$ENV{SKEW})),"\\n"'"'"'; fi\nexec /bin/date "$@"\n' > "$T/skew/date"; chmod +x "$T/skew/date"
for skew in 86400 -86400; do
  fx; fresh; pass PATH="$T/skew:$PATH" SKEW=$skew; s1=$(cat "$RD/since"); fx comment; pass PATH="$T/skew:$PATH" SKEW=$skew; pass PATH="$T/skew:$PATH" SKEW=$skew
  check "repo: a local clock $skew s off loses nothing and replays nothing; since comes from GitHub (got $s1)" '[ "$s1" = $BASE ] && [ $nmail -eq 1 ] && [ "$(cat "$RD/since")" = 2026-02-03T09:00:00Z ]'
done

# --- api 4: MENTIONS_WATCH (account notifications; stub notif-fixtures) and JIRA_DETECT ---
NF="$K/stubs/notif-fixtures"; MD="$T/state/state-mentions"; SINCE0=2026-12-01T00:00:00Z
mfx() { rm -rf "$T/nf"; mkdir -p "$T/nf"; for o in "$@"; do cp -R "$NF/$o/." "$T/nf/"; done; }
mgo() { (cd "$T/cwd" && perl -e 'alarm 20; exec @ARGV' env -u REPO -u PR -u ISSUE -u REPO_WATCH -u JIRA -u MAIL_BOX -u MAIL_ROOT -u MAIL_TO -u JIRA_DETECT -u JIRA_API_SCRIPT \
    GH="$G" GH_LOG="$T/gh.log" GH_NOTIFICATIONS="$T/nf" MENTIONS_WATCH=1 ONCE=1 ME=me STATE_DIR="$T/state" "$@" bash "$S" 2>"$T/err" >"$T/out"); rc=$?
  ncalls=0; [ -f "$T/gh.log" ] && ncalls=$(wc -l < "$T/gh.log" | tr -d ' '); nl=0; [ -f "$MD/mentions.jsonl" ] && nl=$(wc -l < "$MD/mentions.jsonl" | tr -d ' '); }
mpass() { rm -f "$T/gh.log" "$T/gh.log.method"; mgo "$@"; }
mfresh() { fresh; rm -f "$T/gh.log.method"; }
trl() { jq -r '[.number,.trusted]|join(":")' "$MD/mentions.jsonl" | tr '\n' ' '; }
nums() { jq -r '.number' "$MD/mentions.jsonl" 2>/dev/null | sort -n | tr '\n' ' '; }
mkdir -p "$T/skew2"; printf '#!/bin/bash\nif [ "$*" = "+%%s" ]; then perl -e '"'"'print time+$ENV{SKEW},"\\n"'"'"'; else exec /bin/date "$@"; fi\n' > "$T/skew2/date"; chmod +x "$T/skew2/date"

mfx basic; mfresh; mgo MENTIONS_WATCH=2;  check "MENTIONS_WATCH=2 exits 2 with a message" '[ $rc -eq 2 ] && grep -q MENTIONS_WATCH "$T/err" && [ $ncalls -eq 0 ]'
for v in REPO=o/r PR=1 ISSUE=7 REPO_WATCH=1 JIRA=ABC-1; do
  mfresh; mgo "$v"; check "MENTIONS_WATCH with ${v%%=*} exits 2 and makes no call" '[ $rc -eq 2 ] && grep -q "MENTIONS_WATCH cannot be combined with ${v%%=*}" "$T/err" && [ $ncalls -eq 0 ]'; done
for bad in foo 'mention,,assign' 'mention ' "mention
assign" 'mention,' ',mention' 'Mention' 'mention,foo'; do
  mfresh; mgo MENTIONS_REASONS="$bad"; check "bad MENTIONS_REASONS rejected: $(printf '%s' "$bad" | tr -c '[:print:]' '?')" '[ $rc -eq 2 ] && grep -q MENTIONS_REASONS "$T/err" && [ $ncalls -eq 0 ]'; done
for bad in yesterday 2026-12-01 2026-12-01T00:00:00 2026-12-01T00:00:00Z2 "2026-12-01T00:00:00Z
x" ' 2026-12-01T00:00:00Z' 2026-1-01T00:00:00Z; do
  mfresh; mgo MENTIONS_SINCE="$bad"; check "bad MENTIONS_SINCE rejected: $(printf '%s' "$bad" | tr -c '[:print:]' '?')" '[ $rc -eq 2 ] && grep -q MENTIONS_SINCE "$T/err" && [ $ncalls -eq 0 ]'; done
mfx basic; mfresh; mgo MENTIONS_SINCE=$SINCE0
check "MENTIONS_WATCH needs no MAIL_BOX and creates no mail folder or events file" '[ $rc -eq 0 ] && [ ! -e "$T/box" ] && [ -z "$(find "$T/state" -name wake -o -name tmp -o -name ambient -o -name events.jsonl)" ]'
mfresh; env -u REPO -u MENTIONS_WATCH GH="$G" ONCE=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" bash "$S" 2>"$T/err" >/dev/null; rc=$?
check "without MENTIONS_WATCH and without REPO the script still stops with 'set REPO=owner/name'" '[ $rc -ne 0 ] && grep -q "set REPO=owner/name" "$T/err" && [ ! -e "$T/state" ]'
mfresh; env -u REPO -u MENTIONS_WATCH GH="$G" ONCE=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" PR=1 bash "$S" 2>"$T/err" >/dev/null; rc=$?
check "without MENTIONS_WATCH, PR with no REPO is the same refusal" '[ $rc -ne 0 ] && grep -q "set REPO=owner/name" "$T/err"'

# selection
mfx basic; mfresh; mpass MENTIONS_SINCE=$SINCE0
check "mentions: default reasons give six lines (PR and Issue x mention, review_requested, assign); read items count; nothing else (got: $(nums))" '[ $rc -eq 0 ] && [ $nl -eq 6 ] && [ "$(nums)" = "10 11 12 20 21 22 " ]'
got10=$(jq -r 'select(.number==10)|[.v,.id,.ts,.reason,.kind,.repo,.trusted,.title]|map(tostring)|join("|")' "$MD/mentions.jsonl")
check "mentions: a PR mention line has v, id <notification id>.<epoch of updated_at>, ts, reason, kind, repo, trusted and title (got $got10)" '[ "$got10" = "1|1001.1796119200|2026-12-01T10:00:00Z|mention|pr|acme/widgets|true|Fix the widget" ]'
got2=$(jq -r 'select(.number==21 or .number==22)|[.number,.kind,.reason]|join(":")' "$MD/mentions.jsonl" | tr '\n' ' ')
check "mentions: Issue lines have kind issue and their own reasons (got $got2)" '[ "$got2" = "21:issue:review_requested 22:issue:assign " ]'
mfx basic; mfresh; mpass MENTIONS_SINCE=$SINCE0 MENTIONS_REASONS=mention,team_mention
check "MENTIONS_REASONS=mention,team_mention: mention (PR, Issue) and team_mention only (got: $(nums))" '[ $rc -eq 0 ] && [ "$(nums)" = "10 16 20 " ]'

# hostile
mfx hostile; mfresh; rm -f /tmp/pwned; mpass MENTIONS_SINCE=$SINCE0
check "hostile: of sixteen bad shapes only the valid one is recorded (got $nl lines: $(nums))" '[ $rc -eq 0 ] && [ $nl -eq 1 ] && [ "$(nums)" = "50 " ]'
ht=$(jq -r '.title' "$MD/mentions.jsonl" 2>/dev/null); hc=$(printf '%s' "$ht" | tr -d '[:print:]' | wc -c | tr -d ' ')
check "hostile: the title is one JSON line of 200 characters with no control character; the quote is kept; nothing ran" '[ ${#ht} -eq 200 ] && [ "$hc" = 0 ] && [ "${ht#He said \"hi\"}" != "$ht" ] && [ ! -e /tmp/pwned ]'
check "hostile: no unexpected argument reaches gh (only the notification and orgs reads)" '[ $ncalls -ge 2 ] && ! grep -qvE "^api (--paginate (notifications\?participating=true&all=true&since=[0-9TZ:-]+&per_page=50|user/orgs --jq \.\[\]\.login))$" "$T/gh.log"'
mfx hostile; mfresh; mpass MENTIONS_SINCE=$SINCE0 MENTIONS_REASONS=mention
check "hostile: a different reason list changes nothing about the rejects" '[ $nl -eq 1 ]'

mfx emu; mfresh; mpass MENTIONS_SINCE=$SINCE0
check "emu: a notification of an owner with a _shortcode is recorded with that repo; a second underscore in the owner is dropped (got: $(nums))" '[ $rc -eq 0 ] && [ "$(nums)" = "7 " ] && [ "$(jq -r .repo "$MD/mentions.jsonl")" = jcronquist_pfpt/agent-testing-ui ]'
mfx long; mfresh; mpass MENTIONS_SINCE=$SINCE0
check "cap: a notification URL with a 40-character owner is ignored; the 39-or-fewer one is kept (got: $(nums))" '[ $rc -eq 0 ] && [ "$(nums)" = "10 " ]'

# trust
mfx trust; mfresh; mpass MENTIONS_SINCE=$SINCE0
check "trust: private, the account's own public repo and an org's public repo are trusted; a foreign public repo is not" '[ $rc -eq 0 ] && [ "$(trl)" = "1:true 2:true 3:true 4:false " ]'
check "trust: orgs file has the epoch first and lowercase logins" '[ "$(sed -n 1p "$MD/orgs")" -gt 1700000000 ] && [ "$(sed -n "2,\$p" "$MD/orgs" | tr "\n" " ")" = "acme other-org " ]'
mfx trust; mfresh; mpass MENTIONS_SINCE=$SINCE0 GH_FAIL=orgs
check "trust: a failing user/orgs call leaves the pass successful; private and the account's own public repos are trusted, other public repos are not" '[ $rc -eq 0 ] && [ "$(trl)" = "1:true 2:true 3:false 4:false " ] && [ ! -f "$MD/orgs" ]'
mfx trust; mfresh; mkdir -p "$MD"; printf '1\nacme\n' > "$MD/orgs"; mpass MENTIONS_SINCE=$SINCE0 GH_FAIL=orgs
check "trust: a failed refresh keeps the old orgs file and uses it (an org's public repo stays trusted; the account itself always is)" '[ $rc -eq 0 ] && [ "$(trl)" = "1:true 2:true 3:true 4:false " ] && [ "$(sed -n 2p "$MD/orgs")" = acme ]'
mfx trust; mfresh; mpass MENTIONS_SINCE=$SINCE0; c1=$(grep -c "user/orgs" "$T/gh.log"); mpass MENTIONS_SINCE=$SINCE0; c2=$(grep -c "user/orgs" "$T/gh.log")
check "trust: orgs are fetched once and cached for an hour" '[ "$c1" = 1 ] && [ "$c2" = 0 ]'
mpass MENTIONS_SINCE=$SINCE0 PATH="$T/skew2:$PATH" SKEW=3700; check "trust: after an hour the orgs are fetched again (clock seam)" '[ $(grep -c "user/orgs" "$T/gh.log") -eq 1 ]'

# baseline
mfx basic; mfresh; mpass
check "baseline: no since and no MENTIONS_SINCE records nothing, writes since from the Date header, makes one call" '[ $rc -eq 0 ] && [ $nl -eq 0 ] && [ "$(cat "$MD/since")" = 2026-12-01T14:59:19Z ] && [ $ncalls -eq 1 ] && grep -q "^api -i notifications" "$T/gh.log"'
mfx basic; mfresh; mpass GH_DATE="Wed, 02 Dec 2026 01:02:03 GMT" PATH="$T/skew2:$PATH" SKEW=86400; mpass GH_DATE="Wed, 02 Dec 2026 01:02:03 GMT"
check "baseline: since comes from GitHub's Date, not the local clock (a day off), and the next pass records nothing older" '[ "$(cat "$MD/since")" = 2026-12-02T01:02:03Z ] && [ $nl -eq 0 ]'
mfx basic; mfresh; mpass MENTIONS_SINCE=2026-12-01T10:05:00Z
check "baseline: MENTIONS_SINCE is the floor: only the 10:05 notification is recorded; the list is asked 60 s earlier" '[ $rc -eq 0 ] && [ "$(nums)" = "22 " ] && grep -q "since=2026-12-01T10:04:00Z" "$T/gh.log"'
check "baseline: since is the largest updated_at of the response" '[ "$(cat "$MD/since")" = 2026-12-01T10:14:00Z ]'
mfx basic; mfresh; mkdir -p "$MD"; echo 2026-11-01T00:00:00Z > "$MD/since"; mpass MENTIONS_SINCE=2026-12-01T10:05:00Z
check "baseline: a since older than MENTIONS_SINCE is raised to it (nothing older recorded, the list asked from it)" '[ "$(nums)" = "22 " ] && grep -q "since=2026-12-01T10:04:00Z" "$T/gh.log" && ! grep -q "since=2026-10" "$T/gh.log"'
mfx basic; mfresh; mkdir -p "$MD"; echo 2026-12-01T10:12:00Z > "$MD/since"; mpass MENTIONS_SINCE=$SINCE0
check "baseline: a newer since file wins; the overlap is 60 s" 'grep -q "since=2026-12-01T10:11:00Z" "$T/gh.log"'

# idempotence, overlap, trimming
mfx basic; mfresh; mpass MENTIONS_SINCE=$SINCE0; mpass MENTIONS_SINCE=$SINCE0
check "idempotence: the same pass twice records each mention once; seen has six ids" '[ $nl -eq 6 ] && [ $(wc -l < "$MD/seen" | tr -d " ") -eq 6 ]'
mfx basic; mfresh; mpass MENTIONS_SINCE=$SINCE0; echo 2026-11-30T00:00:00Z > "$MD/since"; mpass MENTIONS_SINCE=$SINCE0
check "idempotence: a replay (since lost, the whole list read again) records nothing twice" '[ $nl -eq 6 ] && [ $(wc -l < "$MD/seen" | tr -d " ") -eq 6 ]'
mfx pages; mfresh; mpass MENTIONS_SINCE=$SINCE0; mpass MENTIONS_SINCE=$SINCE0
check "idempotence: a second pass inside the overlap window re-reads seen items and records nothing (since 11:03:30, asked from 11:02:30)" '[ $nl -eq 6 ] && grep -q "since=2026-12-01T11:02:30Z" "$T/gh.log"'
mfx pages; mfresh; mpass MENTIONS_SINCE=$SINCE0
check "pagination: three pages are all read with --paginate and recorded (got: $(nums))" '[ $rc -eq 0 ] && [ "$(nums)" = "31 32 33 41 42 43 " ] && grep -q -- "--paginate" "$T/gh.log"'
mfx basic; mfresh; mkdir -p "$MD"; for i in $(seq 1 1000); do echo '{"v":1,"id":"'$i'.1","ts":"2026-11-01T00:00:00Z","reason":"mention","kind":"pr","repo":"a/b","number":'$i',"trusted":true}'; done > "$MD/mentions.jsonl"
seq 1 2000 | sed 's/$/.1/' > "$MD/seen"; mpass MENTIONS_SINCE=$SINCE0
check "trim: over 1000 lines is cut to the last 500, every line valid JSON, the newest kept; seen cut to 2000" '[ $nl -eq 500 ] && jq -e . "$MD/mentions.jsonl" >/dev/null && jq -e "select(.number==22)" "$MD/mentions.jsonl" >/dev/null && [ $(wc -l < "$MD/seen" | tr -d " ") -eq 2000 ] && tail -1 "$MD/seen" | grep -q "^1006\."'

# failure
mfx basic; mfresh; mkdir -p "$MD"; echo 2026-11-30T00:00:00Z > "$MD/since"; mpass MENTIONS_SINCE=$SINCE0 GH_FAIL=notifications
check "failure: a failing notifications call skips the pass: exit 1, no lines, no seen, status ok false, one stderr line" '[ $rc -eq 1 ] && [ $nl -eq 0 ] && [ ! -e "$MD/seen" ] && grep -q "skipping this pass" "$T/err" && jq -e ".ok==false" "$MD/status.json" >/dev/null'
mpass MENTIONS_SINCE=$SINCE0; check "failure: the next good pass records the mentions" '[ $rc -eq 0 ] && [ $nl -eq 6 ] && jq -e ".ok" "$MD/status.json" >/dev/null'
mfx basic; mfresh; mpass GH_FAIL=date; check "failure: a failing first-pass Date call: exit 1, no since file, status ok false" '[ $rc -eq 1 ] && [ ! -e "$MD/since" ] && jq -e ".ok==false" "$MD/status.json" >/dev/null'
mpass; check "failure: the next first pass works" '[ $rc -eq 0 ] && [ -f "$MD/since" ]'
mfx basic; mfresh; mpass; before=$(cat "$MD/since" 2>/dev/null); mpass MENTIONS_SINCE=$SINCE0 GH_NOTIF_BAD=1
check "failure: malformed JSON skips the pass with no state change" '[ -n "$before" ] && [ $rc -eq 1 ] && [ $ncalls -ge 1 ] && [ $nl -eq 0 ] && [ ! -e "$MD/seen" ] && [ "$(cat "$MD/since")" = "$before" ]'
mpass MENTIONS_SINCE=$SINCE0 GH_FAIL=notifications GH_HTTP=403; check "failure: a 403 names the scope" 'grep -q "notifications or repo scope" "$T/err"'
mpass MENTIONS_SINCE=$SINCE0 GH_FAIL=notifications GH_HTTP=404; check "failure: a 404 names the scope" 'grep -q "notifications or repo scope" "$T/err"'

# read-only and files
macc() { cat "$T/gh.log.method" >> "$T/methods"; }
mfx basic; mfresh; : > "$T/methods"; mpass; macc; mpass MENTIONS_SINCE=$SINCE0; macc; mpass; macc; mpass MENTIONS_SINCE=$SINCE0 GH_FAIL=orgs; macc
mfx trust; mpass MENTIONS_SINCE=$SINCE0; macc
check "read-only: every gh call is a GET without -f, -F, --method, -X or --input (got $(wc -l < "$T/methods" | tr -d " ") calls)" '[ $(wc -l < "$T/methods" | tr -d " ") -ge 6 ] && ! grep -qvE "^GET api " "$T/methods" && ! grep -qE " (-f|-F|--field|--raw-field|--method|-X|--input) " "$T/methods"'
mfx basic; mfresh; mpass; mpass MENTIONS_SINCE=$SINCE0; mpass MENTIONS_SINCE=$SINCE0
check "files: watch.json kind mentions with no repo and no number; status.json item; no events.jsonl" 'jq -e ".kind==\"mentions\" and (has(\"repo\")|not) and (has(\"number\")|not) and .pid>1 and .delivery==\"wake\"" "$MD/watch.json" >/dev/null && jq -e ".ok and .item.title==\"Mentions\" and .item.url==\"https://github.com/notifications\"" "$MD/status.json" >/dev/null && [ ! -e "$MD/events.jsonl" ]'
mfx basic; mfresh; mpass; c1=$ncalls; mpass; c2=$ncalls; mpass; c3=$ncalls
check "calls: first pass 1, the pass that fetches the orgs 2, a quiet pass 1 (got $c1 $c2 $c3)" '[ "$c1" = 1 ] && [ "$c2" = 2 ] && [ "$c3" = 1 ]'
mfx basic; mfresh; mpass MENTIONS_SINCE=$SINCE0 STATE_DIR="$T/state2"; check "STATE_DIR is honoured: state-mentions under it" '[ -f "$T/state2/state-mentions/mentions.jsonl" ] && rm -rf "$T/state2"'

# --- JIRA_DETECT (PR mode) ---
SD="$T/state/state-o_r-1"; OLDARGS='pr view 1 --repo o/r --json state,headRefOid,mergeable,reviewDecision,statusCheckRollup,url,mergeStateStatus,title,isDraft'
jgo() { go PR=1 OBSERVE=1 JIRA_DETECT=1 JIRA_API_SCRIPT="$J" "$@"; }
confirms() { grep -c 'fields=summary$' "$T/jira.log" 2>/dev/null; }
fresh; jgo GH_PR_TITLE='ARS-1: do it' JIRA_KEYS=ARS-1
check "detect: a key in the title is confirmed with one Jira call, recorded in jira-detected and status.json item.jiraDetected" '[ $rc -eq 0 ] && [ "$(cat "$SD/jira-detected")" = ARS-1 ] && jq -e ".item.jiraDetected==\"ARS-1\"" "$SD/status.json" >/dev/null && grep -qx "get /rest/api/3/issue/ARS-1?fields=summary" "$T/jira.log"'
check "detect: the detected key is used as JIRA in the same pass (its title is read)" 'jq -e ".item.jiraTitle==\"Fix the thing\"" "$SD/status.json" >/dev/null'
check "detect: a key found late is baselined silently (no mail from existing Jira comments); the jira file exists" '! grep -rq "new Jira comment" "$T/box/wake" && [ -f "$SD/jira" ]'
fresh; jgo GH_PR_TITLE='ABC-1 title' GH_PR_BRANCH='feat/DEF-2-x' GH_PR_BODY='see GHI-3' JIRA_KEYS=ABC-1,DEF-2,GHI-3
check "detect: with a confirmed key in each of title, branch and body, the title wins" '[ "$(cat "$SD/jira-detected")" = ABC-1 ]'
fresh; jgo GH_PR_TITLE='no key here' GH_PR_BRANCH='feat/DEF-2-x' GH_PR_BODY='see GHI-3' JIRA_KEYS=DEF-2,GHI-3
check "detect: with no key in the title, the branch wins over the body" '[ "$(cat "$SD/jira-detected")" = DEF-2 ]'
fresh; jgo GH_PR_TITLE='no key here' GH_PR_BRANCH='plain' GH_PR_BODY='see GHI-3 and ABC-9' JIRA_KEYS=ABC-9
check "detect: a body candidate Jira refuses is skipped and the next confirmed one wins" '[ "$(cat "$SD/jira-detected")" = ABC-9 ]'
fresh; jgo GH_PR_TITLE='ABC-1 first' GH_PR_BRANCH='feat/DEF-2' JIRA_KEYS=DEF-2
check "detect: a refused title candidate is asked first, then the branch's confirmed key wins" '[ "$(cat "$SD/jira-detected")" = DEF-2 ] && [ "$(grep fields=summary "$T/jira.log" | head -1)" = "get /rest/api/3/issue/ABC-1?fields=summary" ]'
fresh; jgo GH_PR_TITLE='Bump UTF-8 and SHA-256 per ISO-8601' JIRA_KEYS=ARS-1
check "detect: UTF-8, SHA-256 and ISO-8601 are asked, refused by Jira, and nothing is detected" '[ $rc -eq 0 ] && [ "$(confirms)" = 3 ] && [ ! -e "$SD/jira-detected" ] && ! jq -e ".item|has(\"jiraDetected\")" "$SD/status.json" >/dev/null && jq -e ".ok" "$SD/status.json" >/dev/null'
fresh; jgo GH_PR_TITLE='AA-1 BB-2 CC-3 DD-4 EE-5' JIRA_KEYS=ZZ-9; c1=$(confirms); jgo GH_PR_TITLE='AA-1 BB-2 CC-3 DD-4 EE-5' JIRA_KEYS=ZZ-9; c2=$(confirms); jgo GH_PR_TITLE='AA-1 BB-2 CC-3 DD-4 EE-5' JIRA_KEYS=ZZ-9; c3=$(confirms)
check "detect: at most 3 candidates are asked per pass and an asked candidate is not asked again within the hour (got $c1 $c2 $c3)" '[ "$c1" = 3 ] && [ "$c2" = 5 ] && [ "$c3" = 5 ] && [ "$(grep fields=summary "$T/jira.log" | sort | uniq -d | wc -l | tr -d " ")" = 0 ]'
jgo GH_PR_TITLE='AA-1 BB-2 CC-3 DD-4 EE-5' JIRA_KEYS=ZZ-9 PATH="$T/skew2:$PATH" SKEW=3700
check "detect: a refused candidate is asked again after an hour (clock seam), still at most 3 (got $(confirms))" '[ "$(confirms)" = 8 ]'
fresh; jgo GH_PR_TITLE='ARS-1 x' JIRA_FAIL=1
check "detect: a failing Jira script never fails the pass, finds nothing and records no key" '[ "$(confirms)" = 1 ] && [ $rc -eq 0 ] && [ ! -e "$SD/jira-detected" ] && jq -e ".ok and (.item|has(\"jiraDetected\")|not)" "$SD/status.json" >/dev/null'
jgo GH_PR_TITLE='ARS-1 x' JIRA_KEYS=ARS-1; check "detect: a failed candidate is not asked again within the hour" '[ "$(confirms)" = 1 ] && [ ! -e "$SD/jira-detected" ]'
jgo GH_PR_TITLE='ARS-1 x' JIRA_KEYS=ARS-1 PATH="$T/skew2:$PATH" SKEW=3700; check "detect: the retry after an hour confirms and records the key" '[ "$(cat "$SD/jira-detected")" = ARS-1 ]'
fresh; jgo GH_PR_TITLE='ARS-1 x' JIRA_KEYS=ARS-1; rm -f "$T/jira.log"; jgo GH_PR_TITLE='ARS-1 x other BRS-2' JIRA_KEYS=ARS-1,BRS-2
check "detect: a second run starts with the stored key: no confirmation call, the ticket is polled" '[ "$(confirms)" = 0 ] && grep -q "issue/ARS-1/comment" "$T/jira.log" && ! grep -q BRS-2 "$T/jira.log" && jq -e ".item.jiraDetected==\"ARS-1\"" "$SD/status.json" >/dev/null'
fresh; jgo JIRA=ABC-1 GH_PR_TITLE='XYZ-9 other' JIRA_KEYS=XYZ-9,ABC-1
check "detect: with JIRA set detection is off, no confirmation and no jiraDetected" '[ "$(confirms)" = 0 ] && [ ! -e "$SD/jira-detected" ] && ! jq -e ".item|has(\"jiraDetected\")" "$SD/status.json" >/dev/null'
fresh; mkdir -p "$SD"; echo ARS-1 > "$SD/jira-detected"; go PR=1 OBSERVE=1 JIRA_API_SCRIPT="$J" GH_PR_TITLE='ARS-1 x' JIRA_KEYS=ARS-1
check "detect: with JIRA_DETECT unset a leftover jira-detected file is not used: no Jira call, no Jira mail, no jiraDetected" '[ $rc -eq 0 ] && [ ! -s "$T/jira.log" ] && ! grep -rq "Jira" "$T/box/wake" && ! jq -e ".item|has(\"jiraDetected\")" "$SD/status.json" >/dev/null && [ ! -e "$SD/jira" ]'
fresh; go PR=1 OBSERVE=1 GH_LOG="$T/gh.log"; a1=$(grep '^pr view' "$T/gh.log"); n1=$ncalls; fresh; jgo GH_PR_TITLE='x'; a2=$(grep '^pr view' "$T/gh.log")
check "detect: with JIRA_DETECT unset the pr view arguments are exactly the old ones; set, body,headRefName are added to the same call, call count unchanged" '[ "$a1" = "$OLDARGS" ] && [ "$a2" = "$OLDARGS,body,headRefName" ] && [ $ncalls -eq $n1 ]'
fresh; go PR=1 OBSERVE=1 JIRA_DETECT=1 GH_PR_TITLE='ARS-1 x'; check "detect: no JIRA_API_SCRIPT means nothing is detected and no error" '[ $rc -eq 0 ] && [ ! -e "$SD/jira-detected" ] && [ ! -s "$T/err" ]'
fresh; go PR=1 JIRA_DETECT=2; check "JIRA_DETECT=2 exits 2 with a message" '[ $rc -eq 2 ] && grep -q JIRA_DETECT "$T/err"'
rm -f /tmp/pwned
fresh; jgo GH_PR_TITLE="$(printf 'line1\n"q" $(touch /tmp/pwned) `id` lower-1 ars-6 ARS-5 x;y')" GH_PR_BODY='$(touch /tmp/pwned); BAD_1-2 A-1 TOOLONGKEYXX-1 ARS-0 ARS-01' JIRA_KEYS=ARS-5
check "detect: a hostile title only ever reaches the Jira script as the validated key (every logged call is a fixed path)" '[ "$(cat "$SD/jira-detected")" = ARS-5 ] && ! grep -qvE "^get /rest/api/3/issue/[A-Z][A-Z0-9]{1,9}-[1-9][0-9]{0,6}(\?fields=summary|/comment\?orderBy=created&maxResults=100|\?fields=status,summary)$" "$T/jira.log" && [ ! -e /tmp/pwned ]'
fresh; go ISSUE=7 JIRA_DETECT=1 JIRA_API_SCRIPT="$J" GH_PR_TITLE='ARS-1'; check "detect: issue mode ignores JIRA_DETECT" '[ $rc -eq 0 ] && [ ! -s "$T/jira.log" ] && [ ! -e "$ID/jira-detected" ]'
fx; fresh; pass JIRA_DETECT=1 JIRA_API_SCRIPT="$J"; check "detect: repo mode ignores JIRA_DETECT" '[ $rc -eq 0 ] && [ ! -s "$T/jira.log" ]'

# --- conflict check (CONFLICT_CHECK=1): real git on local temp repos, stub gh (tests/stubs/pulls-fixtures) ---
. "$K/stubs/pulls-fixtures/lib.sh"
GREAL=$(command -v git); DUREAL=$(command -v du); PD="$T/pf"; RD="$T/state/state-o_r-repo"; CDIR="$RD/conflicts"
mkdir -p "$T/shim" "$T/bin2"; cp "$K/stubs/git-old" "$T/shim/git"
printf '#!/bin/bash\necho du >> "$GIT_LOG"\nexec "%s" "$@"\n' "$DUREAL" > "$T/shim/du"; chmod +x "$T/shim/du"
printf '#!/bin/bash\nc=$(( $(cat "$SLEEPN" 2>/dev/null || echo 0) + 1 )); echo $c > "$SLEEPN"\n[ $c -lt "$SLEEPMAX" ] && exit 0\ntouch "$SLEEPN.stop"; exec /bin/sleep 30\n' > "$T/bin2/sleep"; chmod +x "$T/bin2/sleep"
SPAWNED=""
gkill() { # pid: signals only a process this test spawned (never pid <= 1, a group or an unknown pid)
  case "$1" in ''|*[!0-9]*) echo "gkill: not a pid: '$1'" >&2; return 1;; esac
  [ "$1" -gt 1 ] || { echo "gkill: refusing pid $1" >&2; return 1; }
  case " $SPAWNED " in *" $1 "*) ;; *) echo "gkill: pid $1 was not spawned by this test" >&2; return 1;; esac
  pkill -P "$1" 2>/dev/null; kill "$1" 2>/dev/null; return 0
}
cinit() { pf_init "$PD"; cp -R "$RF/base/." "$PD/"; }
cgo() { (cd "$T/cwd" && perl -e 'alarm 120; exec @ARGV' env GH="$G" GH_LOG="$T/gh.log" REPO=o/r ONCE=1 ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" REPO_WATCH=1 GH_FIXTURES="$PD" \
    CONFLICT_CHECK=1 CONFLICT_REMOTE="$PD/origin.git" PATH="$T/shim:$PATH" GIT_REAL="$GREAL" GIT_LOG="$T/git.log" "$@" bash "$S" 2>"$T/err" >"$T/out"); rc=$?
  nmail=$(find "$T/box/wake" -type f 2>/dev/null | wc -l | tr -d ' '); ncalls=0; [ -f "$T/gh.log" ] && ncalls=$(wc -l < "$T/gh.log" | tr -d ' '); return 0; }
cpass() { rm -f "$T/gh.log" "$T/gh.log.method" "$T/git.log" "$T/git.log.args"; cgo "$@"; [ -f "$T/gh.log.method" ] && cat "$T/gh.log.method" >> "$T/cmethods"; return 0; }
loopn() { # passes, env...: one process that runs that many passes (a sleep stub holds it after the last), then is stopped
  local n=$1 i; shift; rm -f "$T/gh.log" "$T/gh.log.method" "$T/git.log" "$T/git.log.args" "$T/sleepn" "$T/sleepn.stop"
  ( cd "$T/cwd" && exec env GH="$G" GH_LOG="$T/gh.log" REPO=o/r ME=me MAIL_BOX="$T/box" STATE_DIR="$T/state" REPO_WATCH=1 GH_FIXTURES="$PD" INTERVAL=1 SLEEPN="$T/sleepn" SLEEPMAX=$n \
      CONFLICT_CHECK=1 CONFLICT_REMOTE="$PD/origin.git" PATH="$T/bin2:$T/shim:$PATH" GIT_REAL="$GREAL" GIT_LOG="$T/git.log" "$@" bash "$S" >/dev/null 2>&1 ) & BG=$!
  SPAWNED="$SPAWNED $BG"
  for i in $(seq 1 200); do [ -f "$T/sleepn.stop" ] && break; sleep 0.25; done
  gkill "$BG"; wait "$BG" 2>/dev/null; [ -f "$T/gh.log.method" ] && cat "$T/gh.log.method" >> "$T/cmethods"; return 0
}
cj() { jq -r "$1" "$RD/conflicts.json" 2>/dev/null; }
nlog() { grep -c -- "$1" "$T/git.log" 2>/dev/null; }
: > "$T/cmethods"; mkdir -p "$T/cwd"

# validation and the unset case
for bad in 2 yes 0 true; do fresh; cinit; cpass CONFLICT_CHECK=$bad; check "CONFLICT_CHECK=$bad exits 2" '[ $rc -eq 2 ] && grep -q CONFLICT_CHECK "$T/err" && [ ! -e "$RD/conflicts.json" ]'; done
fresh; cinit; cpass CONFLICT_CHECK=1 REPO_WATCH= PR=1; check "CONFLICT_CHECK=1 without REPO_WATCH exits 2 with a message" '[ $rc -eq 2 ] && grep -q "CONFLICT_CHECK needs REPO_WATCH=1" "$T/err"'
fresh; cinit; cpass CONFLICT_CHECK=1 REPO_WATCH= ISSUE=7; check "CONFLICT_CHECK=1 in issue mode exits 2" '[ $rc -eq 2 ]'
fresh; cinit; cpass CONFLICT_CHECK= CONFLICT_OVERLAP=1; check "CONFLICT_OVERLAP=1 without CONFLICT_CHECK exits 2" '[ $rc -eq 2 ] && grep -q "CONFLICT_OVERLAP needs CONFLICT_CHECK=1" "$T/err"'
fresh; cinit; cpass CONFLICT_OVERLAP=2; check "CONFLICT_OVERLAP=2 exits 2" '[ $rc -eq 2 ] && grep -q CONFLICT_OVERLAP "$T/err"'
for v in CONFLICT_MAX_PRS CONFLICT_PAIRS_PER_PASS CONFLICT_MIRROR_MAX_MB CONFLICT_FETCH_TIMEOUT CONFLICT_DIFF_MAX CONFLICT_VIEWER_EVERY CONFLICT_GC_EVERY; do
  for bad in 0 abc -1 1.5; do fresh; cinit; cpass "$v=$bad"; check "$v=$bad exits 2" '[ $rc -eq 2 ] && grep -q "$v" "$T/err"'; done; done
fresh; cinit; cpass CONFLICT_REMOTE=rel/path; check "relative CONFLICT_REMOTE exits 2" '[ $rc -eq 2 ] && grep -q CONFLICT_REMOTE "$T/err"'
fresh; cinit; cpass CONFLICT_CHECK= CONFLICT_REMOTE="$T/none" CONFLICT_MAX_PRS=abc; check "unset: the tunables are not even validated and no call is added (calls: $ncalls)" '[ $rc -eq 0 ] && [ $ncalls -eq 1 ]'
check "unset: no conflicts.json, mirror, overlap folder or conflicts folder; git never called" '[ ! -e "$RD/conflicts.json" ] && [ ! -e "$RD/mirror.git" ] && [ ! -e "$RD/overlap" ] && [ ! -e "$CDIR" ] && [ ! -e "$T/git.log" ]'
cpass CONFLICT_CHECK=; check "unset: a second pass adds no call either (no pulls list, no viewer)" '! grep -q "pulls?state=open" "$T/gh.log" && ! grep -q "^api user" "$T/gh.log" && [ ! -e "$CDIR" ]'

# a conflicting pair, a disjoint pair, an overlapping pair
cinit; pf_pr "$PD" 1 main f.txt 3 AAA Alice; pf_pr "$PD" 2 main f.txt 3 BBB Bob; fresh; cpass
check "conflict: two PRs editing the same line give a conflict pair naming the file" '[ $rc -eq 0 ] && [ "$(cj ".ok")" = true ] && [ "$(cj ".pairs|length")" = 1 ] && [ "$(cj ".pairs[0]|[.a,.b,.kind,(.files|join(\",\"))]|join(\" \")")" = "1 2 conflict f.txt" ]'
check "conflict: the pair has both full heads and an ISO time; counts say 1 checked, 0 queued, 0 skipped" 'jq -e ".v==1 and (.ts|test(\"^[0-9]{4}-\")) and (.pairs[0].aHead|test(\"^[0-9a-f]{40}$\")) and (.pairs[0].bHead|test(\"^[0-9a-f]{40}$\")) and (.pairs[0].at|test(\"Z$\")) and .checked==1 and .queued==0 and .skippedPrs==0 and (.git|test(\"^2\\\\.\"))" "$RD/conflicts.json" >/dev/null'
check "conflict: prs lists both PRs with base and author; viewer is recorded; mirrorBytes is positive" '[ "$(cj "[.prs[]|\"\(.n):\(.base):\(.author)\"]|sort|join(\",\")")" = "1:main:Alice,2:main:Bob" ] && [ "$(cj .viewer)" = me ] && [ "$(cj .mirrorBytes)" -gt 0 ]'
check "conflict: a repo pass costs one extra pulls list and one viewer call (calls: $ncalls)" '[ $ncalls -eq 3 ] && grep -q "repos/o/r/pulls?state=open&per_page=100" "$T/gh.log" && grep -q "^api user" "$T/gh.log"'
check "conflict: files only under STATE: mirror.git is bare, nothing is checked out, the working directory is empty" '[ -f "$RD/mirror.git/HEAD" ] && [ ! -e "$RD/mirror.git/.git" ] && [ -z "$(ls -A "$T/cwd")" ]'
cinit; pf_pr "$PD" 1 main g.txt 1 X; pf_pr "$PD" 2 main k.txt 0 Y; fresh; cpass CONFLICT_OVERLAP=1
check "disjoint: two PRs touching different files merge clean, are not listed, and count as checked" '[ "$(cj ".pairs|length")" = 0 ] && [ "$(cj .checked)" = 1 ] && [ "$(cj .queued)" = 0 ] && { [ ! -d "$RD/overlap" ] || [ -z "$(ls -A "$RD/overlap")" ]; }'
cinit; pf_pr "$PD" 1 main f.txt 2 AAA; pf_pr "$PD" 2 main f.txt 8 BBB; fresh; cpass
check "overlap off: two PRs editing different lines of one file are a clean pair, not listed" '[ "$(cj ".pairs|length")" = 0 ] && [ "$(cj .checked)" = 1 ] && [ ! -d "$RD/overlap" ]'
cpass CONFLICT_OVERLAP=1
H1=$(git -C "$PD/origin.git" rev-parse refs/pull/1/head); H2=$(git -C "$PD/origin.git" rev-parse refs/pull/2/head); OF="$RD/overlap/1-2-${H1:0:7}-${H2:0:7}.json"
check "overlap on (after off): the clean pair is rechecked and listed as overlap with the shared file" '[ "$(cj ".pairs|length")" = 1 ] && [ "$(cj ".pairs[0]|[.kind,(.files|join(\",\"))]|join(\" \")")" = "overlap f.txt" ] && [ "$(cj .checked)" = 1 ]'
check "overlap file: v 1, files, both sides with number, head, title, body, a diff of the shared file only, truncated false" '[ -f "$OF" ] && jq -e --arg h1 "$H1" --arg h2 "$H2" ".v==1 and .files==[\"f.txt\"] and .a.n==1 and .b.n==2 and .a.head==\$h1 and .b.head==\$h2 and .a.title==\"PR 1\" and .a.body==\"body of 1\" and (.a.diff|test(\"\\\\+AAA\")) and (.a.diff|test(\"BBB\")|not) and (.b.diff|test(\"\\\\+BBB\")) and .a.truncated==false and .b.truncated==false" "$OF" >/dev/null'
check "overlap: every diff call carries --no-ext-diff and --no-textconv, nothing is checked out (diff calls: $(nlog ' diff '))" '[ $(nlog " diff ") -ge 4 ] && [ $(grep " diff " "$T/git.log" | grep -c -- "--no-textconv") -eq $(nlog " diff ") ] && [ $(grep " diff " "$T/git.log" | grep -c -- "--no-ext-diff") -eq $(nlog " diff ") ] && [ $(grep " merge-tree " "$T/git.log" | grep -c -- "--write-tree") -eq $(nlog merge-tree) ] && ! grep -qE " (checkout|worktree|read-tree|reset|clone) " "$T/git.log"'
cpass CONFLICT_OVERLAP=1; check "overlap: an unchanged second pass keeps the file and rechecks nothing" '[ -f "$OF" ] && [ $(nlog merge-tree) -eq 0 ] && [ $(nlog " fetch ") -eq 0 ]'
cpass; check "overlap switched off again: the pair is dropped from the file and the overlap file is pruned" '[ "$(cj ".pairs|length")" = 0 ] && [ ! -e "$OF" ]'
cpass CONFLICT_OVERLAP=1 CONFLICT_DIFF_MAX=10
check "overlap: with the file gone the pair is rechecked; a diff over CONFLICT_DIFF_MAX is cut to it and truncated is true on both sides" '[ -f "$OF" ] && [ "$(jq -r ".a.diff|length" "$OF")" -le 10 ] && [ "$(jq -r ".a.diff|length" "$OF")" -gt 0 ] && jq -e ".a.truncated==true and .b.truncated==true" "$OF" >/dev/null'

# same-base filter
cinit; pf_branch "$PD" dev; pf_pr "$PD" 1 main f.txt 3 AAA; pf_pr "$PD" 2 dev f.txt 3 BBB; pf_pr "$PD" 3 main f.txt 3 CCC; fresh; cpass
check "same base: only PRs on one base are paired (1 and 3 conflict; 2 on dev is compared with neither)" '[ "$(cj ".pairs|map(\"\(.a)-\(.b)\")|join(\",\")")" = "1-3" ] && [ "$(cj .checked)" = 1 ] && [ $(nlog merge-tree) -eq 1 ] && [ "$(cj ".prs|length")" = 3 ]'
check "same base: only the base of the pairs being checked is fetched (refs/base/main; dev has no pair)" '[ "$(git -C "$RD/mirror.git" for-each-ref --format="%(refname)" refs/base | tr "\n" " ")" = "refs/base/main " ]'

# only the pairs of a changed PR are rechecked; a restart with nothing new does no git work
cinit; pf_pr "$PD" 1 main g.txt 1 X; pf_pr "$PD" 2 main h.txt 1 Y; pf_pr "$PD" 3 main k.txt 0 Z; fresh; cpass
check "recheck: the first pass trial-merges all 3 pairs (merge-tree calls: $(nlog merge-tree))" '[ $(nlog merge-tree) -eq 3 ] && [ "$(wc -l < "$CDIR/pairs" | tr -d " ")" = 3 ]'
cpass; check "stale-state restart with an unchanged set: no fetch, no merge-tree, still 3 checked" '[ $(nlog " fetch ") -eq 0 ] && [ $(nlog merge-tree) -eq 0 ] && [ "$(cj .checked)" = 3 ]'
pf_push "$PD" 3 k.txt 0 ZZ; H3=$(git -C "$PD/origin.git" rev-parse refs/pull/3/head); cpass
check "recheck: a new commit on PR 3 rechecks only its two pairs; the pairs file keeps all 3 and carries the new head" '[ $(nlog merge-tree) -eq 2 ] && [ "$(wc -l < "$CDIR/pairs" | tr -d " ")" = 3 ] && [ "$(cj .checked)" = 3 ] && ! grep merge-tree "$T/git.log" | grep -q "refs/pr/1 refs/pr/2" && [ "$(jq -s "map(select(.a==3 or .b==3)|(.aHead,.bHead)|select(.==\"$H3\"))|length" "$CDIR/pairs")" = 2 ]'
cinit; pf_pr "$PD" 1 main f.txt 3 AAA; pf_pr "$PD" 2 main f.txt 3 BBB; fresh; cpass; pf_pr "$PD" 1 main f.txt 3 AAA2; cpass
check "recheck: a force-pushed head replaces the pair's head and the conflict is still listed (merge-tree calls: $(nlog merge-tree))" '[ "$(cj ".pairs|length")" = 1 ] && [ "$(cj ".pairs[0].aHead")" = "$(git -C "$PD/origin.git" rev-parse refs/pull/1/head)" ] && [ $(nlog merge-tree) -eq 1 ]'

# closed PR, stale refs, disk (B2)
cinit; pf_big "$PD" 1 main 3; pf_pr "$PD" 2 main g.txt 1 X; pf_pr "$PD" 3 main h.txt 1 Y; fresh; cpass
B1=$(git -C "$PD/origin.git" rev-parse refs/pull/1/head); SZ1=$(du -sk "$RD/mirror.git" | cut -f1)
check "disk: with a 3 MB PR open the mirror holds its objects (du $SZ1 KB) and refs/pr/1..3" '[ "$SZ1" -gt 2500 ] && git -C "$RD/mirror.git" cat-file -e "$B1" && [ "$(git -C "$RD/mirror.git" for-each-ref refs/pr | wc -l | tr -d " ")" = 3 ]'
pf_close "$PD" 1; cpass
check "closed PR: refs/pr/1 is deleted and its pairs leave conflicts.json, pairs and prs" '! git -C "$RD/mirror.git" show-ref --verify -q refs/pr/1 && [ "$(git -C "$RD/mirror.git" for-each-ref refs/pr | wc -l | tr -d " ")" = 2 ] && [ "$(cj ".prs|length")" = 2 ] && [ "$(cj .checked)" = 1 ] && ! grep -q "^1 " "$CDIR/prs" && ! grep -q "\"a\":1" "$CDIR/pairs"'
check "closed PR: without a gc pass its objects are still there (the ref went, the space did not yet)" 'git -C "$RD/mirror.git" cat-file -e "$B1"'
cpass CONFLICT_GC_EVERY=1; SZ2=$(du -sk "$RD/mirror.git" | cut -f1)
check "closed PR: after gc --prune=now its unique objects are gone and mirror.git shrinks ($SZ1 KB to $SZ2 KB)" '! git -C "$RD/mirror.git" cat-file -e "$B1" 2>/dev/null && [ "$SZ2" -lt "$SZ1" ] && [ "$SZ2" -lt 500 ] && [ $(nlog " gc ") -ge 1 ]'
cinit; pf_branch "$PD" dev; pf_branch "$PD" rel/1; pf_pr "$PD" 1 main g.txt 1 X; pf_pr "$PD" 6 main k.txt 0 V; pf_pr "$PD" 2 dev g.txt 1 Y; pf_pr "$PD" 3 dev h.txt 1 Z; pf_pr "$PD" 4 rel/1 h.txt 1 W; pf_pr "$PD" 5 rel/1 g.txt 1 U; fresh; cpass
check "base refs: refs/base/* for every base in use, a slash encoded as %2F" '[ "$(git -C "$RD/mirror.git" for-each-ref --format="%(refname)" refs/base | tr "\n" " ")" = "refs/base/dev refs/base/main refs/base/rel%2F1 " ]'
pf_close "$PD" 2; pf_close "$PD" 3; pf_close "$PD" 4; pf_close "$PD" 5; cpass
check "base refs: refs/base/dev and refs/base/rel%2F1 are deleted once no open PR uses them" '[ "$(git -C "$RD/mirror.git" for-each-ref --format="%(refname)" refs/base | tr "\n" " ")" = "refs/base/main " ]'
cinit; pf_big "$PD" 1 main 3; pf_pr "$PD" 2 main g.txt 1 X; fresh; cpass; pf_close "$PD" 1; cpass CONFLICT_MIRROR_MAX_MB=2
check "cap: over the cap with a closed PR present, the gc brings the mirror under it and the pass is ok:true with no Off/On (bytes $(cj .mirrorBytes))" '[ "$(cj .ok)" = true ] && [ "$(cj .mirrorBytes)" -lt 2097152 ] && [ $(nlog " gc ") -ge 1 ]'
cinit; pf_big "$PD" 1 main 3; pf_pr "$PD" 2 main g.txt 1 X; fresh; cpass CONFLICT_MIRROR_MAX_MB=2
check "cap: truly over the cap (the 3 MB PR is open) is ok:false with the reason after a gc and a re-read; the repo pass still succeeds" '[ $rc -eq 0 ] && [ "$(cj .ok)" = false ] && [ "$(cj .error)" = "mirror over 2 MB" ] && [ $(nlog " gc ") -ge 1 ]'
cpass CONFLICT_MIRROR_MAX_MB=2; check "cap: it stays ok:false on the next pass (it retries cleanup and size each time)" '[ "$(cj .ok)" = false ] && [ "$(cj .error)" = "mirror over 2 MB" ]'
cpass CONFLICT_MIRROR_MAX_MB=2000; check "cap: with the cap raised the next pass is ok:true and the pair is checked (no restart)" '[ "$(cj .ok)" = true ] && [ "$(cj .checked)" = 1 ] && [ "$(cj .error)" = null ]'
cinit; pf_many "$PD" 60 main; fresh; cpass
check "PR cap: 60 open PRs keep the 50 most recently updated and count 10 as skipped" '[ "$(cj ".prs|length")" = 50 ] && [ "$(cj .skippedPrs)" = 10 ] && [ "$(cj ".prs[0].n")" = 60 ]'
MAXB=$(grep " fetch " "$T/git.log" | awk '{n=gsub(/refs\/pull\//,"x"); if(n>m)m=n} END{print m+0}')
DUOK=$(awk '/ fetch /{if(f&&!d)bad=1; f=1; d=0} /^du$/{if(f)d=1} END{print (bad||!d)?"bad":"ok"}' "$T/git.log")
check "batches: 50 PR heads are fetched in 5 batches of at most 10 PR refs (fetch calls: $(nlog ' fetch '), largest batch $MAXB)" '[ $(nlog " fetch ") -eq 5 ] && [ "$MAXB" -le 10 ] && [ "$MAXB" -ge 1 ]'
check "batches: a size check (du) follows every fetch before the next one ($DUOK)" '[ "$DUOK" = ok ]'
check "pair cap: 1225 pairs, 50 checked in the first pass and 1175 queued (merge-tree calls $(nlog merge-tree))" '[ "$(cj .checked)" = 50 ] && [ "$(cj .queued)" = 1175 ] && [ $(nlog merge-tree) -eq 50 ]'
cinit; pf_many "$PD" 6 main; fresh; cpass CONFLICT_PAIRS_PER_PASS=4; c1=$(cj .checked)/$(cj .queued)/$(nlog merge-tree); cpass CONFLICT_PAIRS_PER_PASS=4; c2=$(cj .checked)/$(cj .queued)/$(nlog merge-tree)
cpass CONFLICT_PAIRS_PER_PASS=4; c3=$(cj .checked)/$(cj .queued)/$(nlog merge-tree); cpass CONFLICT_PAIRS_PER_PASS=4; c4=$(cj .checked)/$(cj .queued)/$(nlog merge-tree); cpass CONFLICT_PAIRS_PER_PASS=4; c5=$(cj .checked)/$(cj .queued)/$(nlog merge-tree)
check "pair cap: 15 pairs at 4 a pass are queued and drained over passes (checked/queued/merge-tree: $c1 $c2 $c3 $c4 $c5)" '[ "$c1" = 4/11/4 ] && [ "$c2" = 8/7/4 ] && [ "$c3" = 12/3/4 ] && [ "$c4" = 15/0/3 ] && [ "$c5" = 15/0/0 ] && [ -z "$(tr -d "\n" < "$CDIR/queue")" ]'
fresh; cpass CONFLICT_MAX_PRS=5; check "PR cap: CONFLICT_MAX_PRS=5 of 6 open PRs keeps 5 and counts 1 skipped" '[ "$(cj ".prs|length")" = 5 ] && [ "$(cj .skippedPrs)" = 1 ] && [ "$(cj .checked)" = 10 ]'

# author, viewer, drafts (B3)
cinit; pf_pr "$PD" 1 main f.txt 3 AAA "dependabot[bot]" draft; pf_pr "$PD" 2 main f.txt 3 BBB "-x"; pf_pr "$PD" 3 main g.txt 1 C "$(printf 'a\nb')"; pf_pr "$PD" 4 main h.txt 1 D "$(printf 'a%.0s' $(seq 1 40))"; pf_pr "$PD" 5 main k.txt 0 E "Dev-1"; fresh; cpass
check "author: a [bot] login and Dev-1 are kept; -x, a newline and 40 characters are dropped" '[ "$(cj "[.prs[]|select(.author!=null)|.n]|sort|join(\",\")")" = "1,5" ] && [ "$(cj ".prs[]|select(.n==1)|.author")" = "dependabot[bot]" ] && [ "$(cj ".prs|length")" = 5 ]'
check "draft: a draft pair is checked and listed; draft:true is only on the draft PR" '[ "$(cj ".pairs|map(\"\(.a)-\(.b)\")|join(\",\")")" = "1-2" ] && [ "$(cj "[.prs[]|select(.draft==true)|.n]|join(\",\")")" = 1 ]'
for v in "-x" "$(printf 'a\nb')" "$(printf 'a%.0s' $(seq 1 40))" "a b"; do fresh; cpass GH_VIEWER="$v"; check "viewer: an invalid login is not recorded ($(printf '%s' "$v" | tr -c '[:print:]' '?'))" '[ "$(cj .ok)" = true ] && [ "$(cj ".viewer")" = null ]'; done
fresh; cpass GH_VIEWER=jcronquist_pfpt; check "viewer: an EMU login with a _shortcode is accepted" '[ "$(cj .viewer)" = jcronquist_pfpt ]'
for v in "a_b_c" "_a" "a_" "a_b-c" "$(printf 'a%.0s' $(seq 1 37))_ab"; do fresh; cpass GH_VIEWER="$v"; check "viewer: $v is not a login and is not recorded" '[ "$(cj .ok)" = true ] && [ "$(cj ".viewer")" = null ]'; done
cinit; pf_pr "$PD" 1 main f.txt 3 AAA "jcronquist_pfpt"; pf_pr "$PD" 2 main f.txt 3 BBB "jcronquist_pfpt[bot]"; pf_pr "$PD" 3 main g.txt 1 C "a_b_c"; fresh; cpass
check "author: an EMU login with a _shortcode and its [bot] form are kept; a second underscore is dropped" '[ "$(cj ".prs[]|select(.n==1)|.author")" = jcronquist_pfpt ] && [ "$(cj ".prs[]|select(.n==2)|.author")" = "jcronquist_pfpt[bot]" ] && [ "$(cj ".prs[]|select(.n==3)|.author")" = null ]'
fresh; cpass GH_VIEWER='ci[bot]'; check "viewer: ci[bot] is accepted" '[ "$(cj .viewer)" = "ci[bot]" ]'
fresh; cpass; cpass GH_FAIL=viewer; check "viewer: a failing gh api user keeps the last viewer and does not fail the pass" '[ $rc -eq 0 ] && [ "$(cj .viewer)" = me ] && [ "$(cj .ok)" = true ] && grep -q "^api user" "$T/gh.log"'
fresh; cpass GH_FAIL=viewer; check "viewer: failing from the start leaves it out and the pass still works" '[ $rc -eq 0 ] && [ "$(cj .viewer)" = null ] && [ "$(cj .ok)" = true ]'
cinit; pf_pr "$PD" 1 main f.txt 3 AAA; pf_pr "$PD" 2 main f.txt 3 BBB; fresh; loopn 5 CONFLICT_VIEWER_EVERY=2
check "viewer: gh api user is called at the start and every 2nd pass of one process (calls: $(grep -c '^api user' "$T/gh.log"), 5 passes)" '[ $(grep -c "^api user" "$T/gh.log") -eq 3 ]'
fresh; loopn 7 CONFLICT_GC_EVERY=3
check "gc: git gc --prune=now runs every CONFLICT_GC_EVERY passes (calls: $(nlog ' gc '), 7 passes)" '[ $(nlog " gc ") -eq 2 ]'

# git too old or missing: ok:false, the repo mail still goes out
cinit; fresh; cpass CONFLICT_CHECK=; cp -R "$RF/new/." "$PD/"; cpass GIT_FAKE_VERSION=2.30.0
check "old git: conflicts.json is ok:false 'needs git 2.38 or newer' with the version, and no mirror or fetch" '[ "$(cj .ok)" = false ] && [ "$(cj .error)" = "needs git 2.38 or newer" ] && [ "$(cj .git)" = 2.30.0 ] && [ ! -e "$RD/mirror.git" ] && [ $(nlog " fetch ") -eq 0 ] && [ $(nlog merge-tree) -eq 0 ]'
check "old git: the repo watch carries on: exit 0 and the repo mails are sent (mails: $nmail)" '[ $rc -eq 0 ] && [ $nmail -ge 1 ]'
cpass GIT_FAKE_VERSION=none; check "no git: the same ok:false, exit 0" '[ $rc -eq 0 ] && [ "$(cj .error)" = "needs git 2.38 or newer" ]'
cpass GIT_FAKE_VERSION=2.37.9; check "git 2.37.9 is too old" '[ "$(cj .ok)" = false ]'
cpass GIT_FAKE_VERSION=2.38.0; check "git 2.38.0 is accepted" '[ "$(cj .ok)" = true ]'
cpass GIT_FAKE_VERSION=3.0.1; check "git 3.0.1 is accepted" '[ "$(cj .ok)" = true ]'

# failures never fail the repo pass and keep the old pairs
cinit; pf_pr "$PD" 1 main f.txt 3 AAA; pf_pr "$PD" 2 main f.txt 3 BBB; fresh; cpass; pf_pr "$PD" 3 main k.txt 0 C; cpass CONFLICT_REMOTE="$T/nowhere.git"
check "fetch failure: ok:false 'fetch failed...', exit 0, the old pair stays, conflicts/prs is not advanced so it is retried" '[ $rc -eq 0 ] && [ "$(cj .ok)" = false ] && [[ "$(cj .error)" == "fetch failed"* ]] && [ "$(cj ".pairs|length")" = 1 ] && ! grep -q "^3 " "$CDIR/prs"'
cpass; check "fetch failure: the next good pass catches up with PR 3" '[ "$(cj .ok)" = true ] && [ "$(cj .checked)" = 3 ] && grep -q "^3 " "$CDIR/prs"'
cpass GH_FAIL=openpulls; check "pulls list failure: ok:false, exit 0, one stderr line, no git work" '[ $rc -eq 0 ] && [ "$(cj .error)" = "gh api pulls failed" ] && grep -q "conflict check" "$T/err" && [ $(nlog " fetch ") -eq 0 ] && [ $(nlog merge-tree) -eq 0 ]'
cpass; check "pulls list failure: the next pass is ok again" '[ "$(cj .ok)" = true ]'

# hostile values from GitHub never reach git or the file system
cinit; pf_hostile_base "$PD"; pf_pr "$PD" 1 main f.txt 3 AAA; pf_pr "$PD" 2 main f.txt 3 BBB
S1=$(git -C "$PD/origin.git" rev-parse refs/pull/1/head); hn=100
for hb in '-evil' 'a..b' "$(printf 'x\ny')" "c$(printf '\001')d" 'q;touch pwn' 'r:s' '/lead' 'trail/' 'a//b' 'z.lock' '.dot' 'sp ace' "$(printf 'b%.0s' $(seq 1 101))"; do
  hn=$((hn+1)); jq --arg b "$hb" --arg s "$S1" --argjson n "$hn" '. + [{number:$n,title:"h",state:"open",draft:false,updated_at:"2026-02-01T10:59:00Z",user:{login:"dev"},head:{sha:$s},base:{ref:$b}}]' "$PD/open-pulls.json" > "$PD/o.tmp" && mv "$PD/o.tmp" "$PD/open-pulls.json"; done
jq '. + [{number:90,title:"bad sha",state:"open",draft:false,updated_at:"2026-02-01T10:59:00Z",user:{login:"dev"},head:{sha:"-rf"},base:{ref:"main"}},{number:"91",title:"str num",head:{sha:"'$S1'"},base:{ref:"main"}},{number:-5,head:{sha:"'$S1'"},base:{ref:"main"}}]' "$PD/open-pulls.json" > "$PD/o.tmp" && mv "$PD/o.tmp" "$PD/open-pulls.json"
fresh; : > "$T/cwd/.keep"; ORIG=$(find "$PD/origin.git" | sort | cksum); cpass
check "hostile: every PR with a bad base ref (dash, .., newline, control, ;, :, //, .lock, space, 101 chars) or a bad head or number is dropped; the two real PRs remain" '[ $rc -eq 0 ] && [ "$(cj "[.prs[].n]|sort|join(\",\")")" = "1,2" ] && [ "$(cj ".pairs|length")" = 1 ]'
check "hostile: none of the hostile values reaches git (argument log), no argument has a control character, every dash argument is one of our own flags" '! grep -q "evil\|touch\|a\.\.b\|lock\|\.dot\|trail" "$T/git.log" && perl -0777 -e "for (split /\\0/, <STDIN>) { s/\\A\\n//; exit 1 if /[\\x00-\\x1f\\x7f]/ }" < "$T/git.log.args" && ! tr "\\0" "\\n" < "$T/git.log.args" | grep "^-" | grep -qvE "^(-c|-C|-d|-z|-U5|--|--[a-z0-9-]+(=.*)?)\$"'
check "hostile: nothing is created outside STATE (cwd holds only .keep, the origin is untouched, no file is named after a hostile value)" '[ "$(ls -A "$T/cwd")" = .keep ] && [ "$(find "$PD/origin.git" | sort | cksum)" = "$ORIG" ] && [ -z "$(find "$T" -not -path "$PD/*" \( -name "*evil*" -o -name "pwn" -o -name "a..b*" \) 2>/dev/null)" ]'
cinit; pf_hostile_base "$PD"; for n in 1 2; do pf_w "$PD" fetch -q "$PD/origin.git" "+refs/heads/main:refs/remotes/o/main"; pf_w "$PD" checkout -q --detach refs/remotes/o/main
  for f in f.txt -d.txt a..b.txt "nl
x.txt" "ctl$(printf '\001').txt"; do pf_edit "$PD" "$f" 5 "T$n"; done
  pf_commit "$PD" $n main; pf_entry "$PD" $n main dev false; done
fresh; cpass
check "hostile file names: conflicting files with a leading dash, .., a newline or a control character are dropped from the list; f.txt stays" '[ "$(cj ".pairs[0].files|join(\",\")")" = f.txt ] && [ "$(cj .ok)" = true ]'
cinit; pf_hostile_base "$PD"; for n in 1 2; do pf_w "$PD" fetch -q "$PD/origin.git" "+refs/heads/main:refs/remotes/o/main"; pf_w "$PD" checkout -q --detach refs/remotes/o/main
  for f in f.txt -d.txt a..b.txt "nl
x.txt" "ctl$(printf '\001').txt"; do if [ $n = 1 ]; then pf_edit "$PD" "$f" 2 "AAA$n"; else pf_edit "$PD" "$f" 8 "BBB$n"; fi; done
  pf_commit "$PD" $n main; pf_entry "$PD" $n main dev false; done
fresh; cpass CONFLICT_OVERLAP=1
check "hostile file names: shared files with hostile names are dropped from overlap pairs and never become an argument to git" '[ "$(cj ".pairs[0]|[.kind,(.files|join(\",\"))]|join(\" \")")" = "overlap f.txt" ] && ! grep -q -- "-d.txt\|a\.\.b\|ctl" "$T/git.log" && [ "$(jq -r ".files|join(\",\")" "$RD"/overlap/1-2-*.json)" = f.txt ]'

# read-only, and the guarded kill
check "read-only: every gh call of the conflict tests is a GET (the log has $(wc -l < "$T/cmethods" | tr -d ' ') calls), none with -f, -F, --field, --method, -X or --input" '[ $(wc -l < "$T/cmethods" | tr -d " ") -ge 50 ] && ! grep -qv "^GET api " "$T/cmethods" && ! grep -qE " (-f|-F|--field|--raw-field|--method|-X|--input)( |\$)" "$T/cmethods"'
check "gkill refuses pid 1, 0, -1, text and a pid the test did not spawn" '! gkill 1 2>/dev/null && ! gkill 0 2>/dev/null && ! gkill -1 2>/dev/null && ! gkill abc 2>/dev/null && ! gkill $$ 2>/dev/null'

[ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
