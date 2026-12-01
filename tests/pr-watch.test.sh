#!/bin/bash
# Offline test for pr-watch.sh with a stub gh. Run: bash tests/pr-watch.test.sh
S="$(cd "$(dirname "$0")/.." && pwd)/plugins/self-directed/skills/orchestrate/scripts/pr-watch.sh"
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
check "marker: pr-watch-api: 3 in the first 20 lines" 'head -20 "$S" | grep -q "^# pr-watch-api: 3$"'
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

[ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
