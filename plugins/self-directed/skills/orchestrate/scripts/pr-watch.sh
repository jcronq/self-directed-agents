#!/bin/bash
# pr-watch-api: 3
# Watches one PR or one issue (and optionally its Jira ticket) and turns each change into one wake mail.
# Usage: MAIL_BOX=<dir> REPO=owner/name PR=123 pr-watch.sh   (or ISSUE=45; see pr-watch.md for every variable)
# Bash 3.2 compatible (macOS default). Needs: gh (authenticated), jq, perl; python3 only when JIRA_API_SCRIPT is set.
# A failed gh or jq call skips the whole pass: no mail, no state written, one line on stderr.
set -u
R=${REPO:?set REPO=owner/name}
if [ -n "${PR:-}" ] && [ -n "${ISSUE:-}" ]; then echo "pr-watch: set PR or ISSUE, not both" >&2; exit 2; fi
if [ -n "${ISSUE:-}" ]; then MODE=issue; N=$ISSUE; else MODE=pr; N=${PR:-}; fi
[ -n "$N" ] || { echo "pr-watch: set PR=<number> (or ISSUE=<number>)" >&2; exit 2; }
PR=$N
GH=${GH:-gh}                                               # the gh binary; point at a stub to simulate failures
if [ -n "${MAIL_BOX:-}" ]; then BOX=$MAIL_BOX
elif [ -n "${MAIL_ROOT:-}" ] && [ -n "${MAIL_TO:-}" ]; then BOX=$MAIL_ROOT/$MAIL_TO
else echo "pr-watch: set MAIL_BOX=<mailbox dir> (or MAIL_ROOT and MAIL_TO); wake mail goes to <box>/wake" >&2; exit 2; fi
MAIL_ABOUT=${MAIL_ABOUT:-}                                 # optional value for an `about:` header line
INTERVAL=${INTERVAL:-60}
ONCE=${ONCE:-}                                             # non-empty: one pass, then exit
DELIVERY=${DELIVERY:-wake}                                 # wake|ambient: the mailbox directory the mails are written into
WATCH_ROLE=${WATCH_ROLE:-}                                 # review|contribute: a `role:` header in each mail (advisory, nothing is enforced)
SINGLE=${SINGLE:-}; BACKOFF=${BACKOFF:-}                   # non-empty: refuse a second watcher; double the sleep after failed passes
OBSERVE=${OBSERVE:-}; WATCH_ID=${WATCH_ID:-}               # OBSERVE=1 (or WATCH_ID, SINGLE, ISSUE): write watch.json, status.json, events.jsonl
JIRA=${JIRA:-}; JIRA_ME=${JIRA_ME:-}                       # optional ticket key; display name whose comments to ignore
JIRA_API_SCRIPT=${JIRA_API_SCRIPT:-}                       # optional: python script with `get <path>`; Jira is skipped when unset
JIRA_META_EVERY=${JIRA_META_EVERY:-600}                    # seconds between reads of the Jira ticket status and title
bad() { # value -> true when it has a leading dash, whitespace, a control character or ".."
  case "$1" in -*|*..*) return 0;; esac
  [[ $1 =~ [[:space:][:cntrl:]] ]]
}
[[ $BOX == /* ]] && ! [[ $BOX =~ [[:cntrl:]] ]] || { echo "pr-watch: MAIL_BOX (or MAIL_ROOT/MAIL_TO) must be an absolute path with no control characters" >&2; exit 2; }
[ -z "${MAIL_TO:-}" ] || { ! bad "$MAIL_TO" && [[ $MAIL_TO != */* ]]; } || { echo "pr-watch: MAIL_TO must have no slash, whitespace, control characters, .. or leading dash" >&2; exit 2; }
[[ $MAIL_ABOUT =~ [[:cntrl:]] ]] && { echo "pr-watch: MAIL_ABOUT must not contain newlines or control characters" >&2; exit 2; }
[ -z "${STATE_DIR:-}" ] || { [[ $STATE_DIR == /* ]] && ! [[ $STATE_DIR =~ [[:cntrl:]] ]]; } || { echo "pr-watch: STATE_DIR must be an absolute path with no control characters" >&2; exit 2; }
[[ $R =~ ^[^/]+/[^/]+(/[^/]+)?$ ]] && ! bad "$R" || { echo "pr-watch: REPO must be OWNER/REPO or HOST/OWNER/REPO, no leading dash, whitespace, control characters or .." >&2; exit 2; }
[[ $N =~ ^[0-9]+$ ]] || { echo "pr-watch: PR and ISSUE must be digits" >&2; exit 2; }
N=$((10#$N)); PR=$N
[ -z "$JIRA" ] || [[ $JIRA =~ ^[A-Z][A-Z0-9_]+-[0-9]+$ ]] || { echo "pr-watch: JIRA must be a ticket key like ABC-123" >&2; exit 2; }
[[ $INTERVAL =~ ^[0-9]+(\.[0-9]+)?$ ]] && ! [[ $INTERVAL =~ ^0+(\.0+)?$ ]] || { echo "pr-watch: INTERVAL must be a number above 0 (digits, optional fraction)" >&2; exit 2; }
case "$DELIVERY" in wake|ambient) ;; *) echo "pr-watch: DELIVERY must be wake or ambient" >&2; exit 2;; esac
case "$WATCH_ROLE" in ""|review|contribute) ;; *) echo "pr-watch: WATCH_ROLE must be review or contribute" >&2; exit 2;; esac
OR=$R; HOSTN=""; case "$R" in */*/*) HOSTN=${R%%/*}; OR=${R#*/};; esac   # OWNER/REPO, and the GHE host when given
gha() { if [ -n "$HOSTN" ]; then "$GH" api --hostname "$HOSTN" "$@"; else "$GH" api "$@"; fi; }
ME=${ME:-$(gha user --jq .login 2>/dev/null)}              # your own GitHub login: its comments are not reported
[ -n "$ME" ] || { echo "pr-watch: set ME=<your GitHub login> (gh api user failed)" >&2; exit 2; }
if [ "$MODE" = issue ]; then KIND=issue-update; STATE=${STATE_DIR:-$HOME/.pr-watch}/state-$(printf '%s' "$R" | tr '/' '_')-issue-$N; LABEL="Issue $N"
else KIND=pr-update; STATE=${STATE_DIR:-$HOME/.pr-watch}/state-$(printf '%s' "$R" | tr '/' '_')-$PR; LABEL="PR $N"; fi
[ "$MODE" = issue ] || [ -n "$OBSERVE" ] || [ -n "$WATCH_ID" ] || [ -n "$SINGLE" ] && OBS=1 || OBS=""
mkdir -p "$STATE" "$BOX/tmp" "$BOX/$DELIVERY" || exit 2
LME=$(printf '%s' "$ME" | tr 'A-Z' 'a-z')
case "$LME" in *[!a-z0-9_-]*) echo "pr-watch: ME has unexpected characters" >&2; exit 2;; esac

iso() { date -u +%Y-%m-%dT%H:%M:%SZ; }
wjson() { # file, json: write to a temp file, then rename; a failure here never fails the pass
  local tmp="$1.tmp.$$"
  { printf '%s\n' "$2" > "$tmp" && mv "$tmp" "$1"; } 2>/dev/null || rm -f "$tmp" 2>/dev/null
  return 0
}
proc_start() { # pid -> the process start time as UTC ISO (from ps lstart, 1 s resolution), empty when unreadable
  local ls; ls=$(LC_ALL=C ps -o lstart= -p "$1" 2>/dev/null) || return 0
  [ -n "$ls" ] || return 0
  perl -MTime::Local -MPOSIX=strftime -e '
    my %m=(Jan=>0,Feb=>1,Mar=>2,Apr=>3,May=>4,Jun=>5,Jul=>6,Aug=>7,Sep=>8,Oct=>9,Nov=>10,Dec=>11);
    my ($d,$mo,$day,$t,$y)=split " ",$ARGV[0]; my ($h,$mi,$s)=split ":",$t; exit 1 unless defined $m{$mo} && defined $y;
    print strftime("%Y-%m-%dT%H:%M:%SZ", gmtime timelocal($s,$mi,$h,$day,$m{$mo},$y))' "$ls" 2>/dev/null
  return 0
}
STARTED=$(proc_start $$); [ -n "$STARTED" ] || STARTED=$(iso)

LOCK="$STATE/watch.lock"; LOCKED=""
unlock() { [ -n "$LOCKED" ] && { rm -rf "$LOCK"; LOCKED=""; }; return 0; }
lock() { # mkdir is atomic: one starter at a time checks and writes watch.json; a lock whose owner is dead is stale
  local i=0 p
  while ! mkdir "$LOCK" 2>/dev/null; do
    p=$(cat "$LOCK/pid" 2>/dev/null); i=$((i+1))
    if { [ -n "$p" ] && ! kill -0 "$p" 2>/dev/null; } || [ $i -gt 100 ]; then rm -rf "$LOCK"; i=0; continue; fi
    sleep 0.1
  done
  echo $$ > "$LOCK/pid"; LOCKED=1
}
single_check() { # exit 3 when watch.json names a live pr-watch process with the recorded start time
  local opid ostart
  [ -f "$STATE/watch.json" ] || return 0
  opid=$(jq -r '.pid // empty' "$STATE/watch.json" 2>/dev/null); ostart=$(jq -r '.startedAt // empty' "$STATE/watch.json" 2>/dev/null)
  if [[ $opid =~ ^[0-9]+$ ]] && [ "$opid" != $$ ] && kill -0 "$opid" 2>/dev/null; then
    case "$(ps -o command= -p "$opid" 2>/dev/null)" in
      *pr-watch*) [ -n "$ostart" ] && [ "$(proc_start "$opid")" = "$ostart" ] && { echo "pr-watch: another watcher (pid $opid) already runs for $STATE (SINGLE=1)" >&2; exit 3; };;
    esac
  fi
  return 0
}

FAILS=0; ENDED=""; ERR=""; ITEM='{}'; INTERVAL_SEC=$INTERVAL
status_json() { # ok -> the status.json body
  jq -n --arg ts "$(iso)" --argjson ok "$1" --arg err "$ERR" --argjson f "$FAILS" --argjson iv "$INTERVAL_SEC" --arg ended "$ENDED" --argjson item "$ITEM" \
    '{v:1,ts:$ts,ok:$ok}+(if $err!="" then {error:$err} else {} end)+{consecutiveFailures:$f,intervalSec:$iv}+(if $ended!="" then {ended:$ended} else {} end)+(if $item!={} then {item:$item} else {} end)'
}
write_status() { [ -n "$OBS" ] && wjson "$STATE/status.json" "$(status_json "$1")"; return 0; }
on_exit() { # keep the last status and add the exit code
  local rc=$? cur
  [ -n "$OBS" ] || return 0
  if [ -f "$STATE/status.json" ] && cur=$(jq -c --argjson c "$rc" '.+{exitCode:$c}' "$STATE/status.json" 2>/dev/null) && [ -n "$cur" ]; then wjson "$STATE/status.json" "$cur"
  else wjson "$STATE/status.json" "$(jq -n --arg ts "$(iso)" --argjson iv "$INTERVAL_SEC" --argjson c "$rc" '{v:1,ts:$ts,ok:false,consecutiveFailures:0,intervalSec:$iv,exitCode:$c}')"; fi
}
if [ -n "$OBS" ]; then
  if [ -n "$SINGLE" ]; then trap unlock EXIT; lock; single_check; fi
  wjson "$STATE/watch.json" "$(jq -n --arg kind "$MODE" --arg repo "$R" --argjson n "$N" --arg jira "$JIRA" --arg box "$BOX" --arg about "$MAIL_ABOUT" \
    --arg del "$DELIVERY" --argjson iv "$INTERVAL" --argjson pid $$ --arg st "$STARTED" --arg wid "$WATCH_ID" --arg role "$WATCH_ROLE" \
    '{v:1,kind:$kind,repo:$repo,number:$n}+(if $jira!="" then {jira:$jira} else {} end)+{mailBox:$box}+(if $about!="" then {about:$about} else {} end)+(if $role!="" then {role:$role} else {} end)+{delivery:$del,intervalSec:$iv,pid:$pid,startedAt:$st}+(if $wid!="" then {watchId:$wid} else {} end)')"
  unlock; trap on_exit EXIT
fi

send() { # subject, body: write to tmp, then rename into the delivery dir so a reader never sees a partial file
  local ts rand name about="" role=""
  ts=$(perl -MTime::HiRes=gettimeofday -MPOSIX=strftime -e '($s,$u)=gettimeofday; printf "%s.%06dZ", strftime("%Y%m%dT%H%M%S",gmtime $s), $u')
  rand=$(LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 6); name=$ts-pr-watch-$rand.md
  [ -n "$MAIL_ABOUT" ] && about="about: $MAIL_ABOUT
"
  [ -n "$WATCH_ROLE" ] && role="role: $WATCH_ROLE
"
  printf -- '---\nfrom: pr-watch\nsubject: "%s"\nkind: %s\n%s%s---\n%s\n' "$1" "$KIND" "$role" "$about" "$2" > "$BOX/tmp/$name"
  mv "$BOX/tmp/$name" "$BOX/$DELIVERY/$name"
  [ -n "$OBS" ] && { jq -nc --arg ts "$(iso)" --arg s "$1" --arg k "$KIND" --arg m "${name%.md}" '{ts:$ts,subject:$s,kind:$k,mail:$m}' >> "$STATE/events.jsonl"; } 2>/dev/null
  return 0
}
changed() { # key, value -> true when the value differs from the last one seen; first run only records
  local f="$STATE/$1"; if [ ! -f "$f" ]; then printf '%s' "$2" > "$f"; return 1; fi
  [ "$(cat "$f")" != "$2" ] && { printf '%s' "$2" > "$f"; return 0; }; return 1
}
newlines() { # file, current text -> lines in text that are not in file
  comm -13 <(sort "$1") <(sort <<<"$2") | grep -v '^$'
}
fail() { ERR="$1 failed"; echo "pr-watch: $1 failed; skipping this pass (no mail, no state written)" >&2; return 1; }

threads() { # all unresolved review threads not last answered by ME, paging until hasNextPage is false
  local after="" page nodes="" q
  q='query($o:String!,$n:String!,$p:Int!,$a:String){repository(owner:$o,name:$n){pullRequest(number:$p){reviewThreads(first:100,after:$a){pageInfo{hasNextPage endCursor} nodes{id isResolved path comments(last:1){nodes{author{login} body}}}}}}}'
  while :; do
    if [ -n "$after" ]; then page=$(gha graphql -f query="$q" -f o="${OR%%/*}" -f n="${OR##*/}" -F p="$PR" -f a="$after") || return 1
    else page=$(gha graphql -f query="$q" -f o="${OR%%/*}" -f n="${OR##*/}" -F p="$PR") || return 1; fi
    jq -e '.data.repository.pullRequest.reviewThreads' <<<"$page" >/dev/null 2>&1 || return 1
    nodes="$nodes$(jq -r --arg me "$LME" '.data.repository.pullRequest.reviewThreads.nodes[]|select(.isResolved|not)|select((.comments.nodes[0].author.login // "")|ascii_downcase!=$me)|"thread \(.id) \(.path) last by \(.comments.nodes[0].author.login): \(.comments.nodes[0].body[0:200]|gsub("\n";" "))"' <<<"$page")
" || return 1
    [ "$(jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage' <<<"$page")" = true ] || break
    after=$(jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.endCursor' <<<"$page")
  done
  printf '%s' "$nodes" | grep -v '^$'; return 0
}

jira_meta() { # sets JSTATUS and JTITLE from a cache refreshed at most every JIRA_META_EVERY seconds; never fails the pass
  local f="$STATE/jira-meta" now at="" body
  JSTATUS=""; JTITLE=""
  [ -n "$JIRA" ] && [ -n "$JIRA_API_SCRIPT" ] || return 0
  now=$(date +%s); [ -f "$f" ] && at=$(jq -r '.at // empty' "$f" 2>/dev/null)
  if ! [[ $at =~ ^[0-9]+$ ]] || [ $((now - at)) -ge "$JIRA_META_EVERY" ]; then
    body=$(python3 "$JIRA_API_SCRIPT" get "/rest/api/3/issue/$JIRA?fields=status,summary" 2>/dev/null) &&
      body=$(jq -c --argjson at "$now" '{at:$at,status:(.fields.status.name // ""),title:(.fields.summary // "")}' <<<"$body" 2>/dev/null) && [ -n "$body" ] && printf '%s\n' "$body" > "$f" 2>/dev/null
  fi
  [ -f "$f" ] && { JSTATUS=$(jq -r '.status // empty' "$f" 2>/dev/null); JTITLE=$(jq -r '.title // empty' "$f" 2>/dev/null); }
  return 0
}
jira_comments() { # sets jc to "<id> <author>" lines of comments by anyone but JIRA_ME; returns 1 on failure
  jc=""
  if [ -n "$JIRA" ] && [ -n "$JIRA_API_SCRIPT" ]; then
    jc=$(python3 "$JIRA_API_SCRIPT" get "/rest/api/3/issue/$JIRA/comment?orderBy=created&maxResults=100") || { fail "jira"; return 1; }
    jc=$(jq -r --arg me "$JIRA_ME" '.comments[]|select(.author.displayName!=$me)|"\(.id) \(.author.displayName)"' <<<"$jc") || { fail "jira"; return 1; }
  fi
  return 0
}
jira_record() { # after the pass: mail new Jira comments, then record them
  if [ -n "$JIRA" ] && [ -n "$JIRA_API_SCRIPT" ]; then
    if [ -f "$STATE/jira" ]; then
      new=$(newlines "$STATE/jira" "$jc")
      [ -n "$new" ] && send "$JIRA: new Jira comment" "New comment(s) on $JIRA (id author): $new"
    fi
    printf '%s\n' "$jc" > "$STATE/jira"
  fi
}
unanswered() { # comment lines, my latest timestamp -> the lines newer than it
  local line t
  while IFS= read -r line; do
    t=$(grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]+Z' <<<"$line" | head -1)
    [ -n "$line" ] && [ "$t" \> "$2" ] && printf '%s\n' "$line"
  done <<<"$1"
  return 0
}

pass() { # one polling pass; returns 1 (having changed nothing) when any fetch fails, 2 when the PR is closed
  local v head checks state url review cm_i cm_l cm_r cm mine_i mine_l mine_r mine un th ms ci cl cr new title draft csum
  # --- fetch everything first; any failure skips the pass before any mail or state write ---
  v=$("$GH" pr view "$PR" --repo "$R" --json state,headRefOid,mergeable,reviewDecision,statusCheckRollup,url,mergeStateStatus,title,isDraft) || { fail "gh pr view"; return 1; }
  ms=$(jq -r .mergeStateStatus <<<"$v") || { fail "jq"; return 1; }
  head=$(jq -r '.headRefOid[0:7]' <<<"$v") || { fail "jq"; return 1; }
  checks=$(jq -r '[.statusCheckRollup[]|.name+"="+(.conclusion // .status)]|sort|join("; ")' <<<"$v") || { fail "jq"; return 1; }
  state=$(jq -r .state <<<"$v") || { fail "jq"; return 1; }
  url=$(jq -r .url <<<"$v") || { fail "jq"; return 1; }
  review=$(jq -r '(.reviewDecision // "none")+" / "+.mergeable' <<<"$v") || { fail "jq"; return 1; }
  ci=$(gha --paginate "repos/$OR/issues/$PR/comments") || { fail "gh api issue comments"; return 1; }
  cl=$(gha --paginate "repos/$OR/pulls/$PR/comments") || { fail "gh api inline comments"; return 1; }
  cr=$(gha --paginate "repos/$OR/pulls/$PR/reviews") || { fail "gh api reviews"; return 1; }
  cm_i=$(jq -r '.[]|"\(.user.login|ascii_downcase)\tissue \(.id) \(.user.login) \(.created_at): \(.body[0:300]|gsub("\n";" "))"' <<<"$ci") || { fail "jq (issue comments)"; return 1; }
  cm_l=$(jq -r '.[]|"\(.user.login|ascii_downcase)\tinline \(.id) \(.user.login) \(.created_at) \(.path):\(.line): \(.body[0:300]|gsub("\n";" "))"' <<<"$cl") || { fail "jq (inline comments)"; return 1; }
  cm_r=$(jq -r '.[]|"\(.user.login|ascii_downcase)\treview \(.id) \(.user.login) \(.submitted_at) \(.state): \(.body[0:300]|gsub("\n";" "))"' <<<"$cr") || { fail "jq (reviews)"; return 1; }
  mine_i=$(jq -r --arg me "$LME" '.[]|select(.user.login|ascii_downcase==$me)|.created_at' <<<"$ci") || { fail "jq (issue comments)"; return 1; }
  mine_l=$(jq -r --arg me "$LME" '.[]|select(.user.login|ascii_downcase==$me)|.created_at' <<<"$cl") || { fail "jq (inline comments)"; return 1; }
  mine_r=$(jq -r --arg me "$LME" '.[]|select(.user.login|ascii_downcase==$me)|.submitted_at' <<<"$cr") || { fail "jq (reviews)"; return 1; }
  th=$(threads) || { fail "gh api graphql (review threads)"; return 1; }
  jira_comments || return 1
  # comments by anyone but ME (lines are "<login>\t<text>")
  cm=$(printf '%s\n%s\n%s\n' "$cm_i" "$cm_l" "$cm_r" | grep -v '^$' | awk -F'\t' -v me="$LME" '$1!=me{print $2}')
  mine=$(printf '%s\n%s\n%s\n' "$mine_i" "$mine_l" "$mine_r" | grep -v '^$' | sort | tail -1)
  if [ -n "$OBS" ]; then
    jira_meta
    csum=$(jq -r '[.statusCheckRollup[]|(.conclusion // .status)] as $c|if ($c|length)==0 then "none" elif any($c[];.=="FAILURE" or .=="CANCELLED" or .=="TIMED_OUT" or .=="ERROR" or .=="ACTION_REQUIRED" or .=="STARTUP_FAILURE") then "failing" elif any($c[];.=="IN_PROGRESS" or .=="QUEUED" or .=="PENDING" or .=="WAITING" or .=="REQUESTED" or .=="") then "running" else "passing" end' <<<"$v" 2>/dev/null) || csum=""
    ITEM=$(jq -c --arg review "$review" --arg ms "$ms" --arg checks "$csum" --argjson cc "$(printf '%s\n' "$cm" | grep -vc '^$')" --arg js "$JSTATUS" --arg jt "$JTITLE" \
      '{title:.title,url:.url,state:.state,draft:(.isDraft // false),commentCount:$cc,review:$review,mergeState:$ms}+(if $checks!="" then {checks:$checks} else {} end)+(if $js!="" then {jiraStatus:$js} else {} end)+(if $jt!="" then {jiraTitle:$jt} else {} end)' <<<"$v" 2>/dev/null) || ITEM='{}'
    [ -n "$ITEM" ] || ITEM='{}'
  fi

  # --- everything fetched: now mail and record ---
  changed head "$head" && send "PR $PR: new head $head" "New commit on $url: head is now $head. Approvals on the old head may be dismissed; re-check before saying ready to merge."
  changed checks "$head $checks" && send "PR $PR: checks changed" "Head $head. Checks: $checks. $url"
  changed review "$review" && send "PR $PR: review or mergeable changed" "reviewDecision / mergeable: $review. $url"
  if [ -f "$STATE/comments" ]; then
    new=$(newlines "$STATE/comments" "$cm")
    [ -n "$new" ] && send "PR $PR: new comment or review" "$new"
  else # first pass: report what is still unanswered (newer than my latest comment or review), never silently baseline
    un=$(unanswered "$cm" "$mine")
    [ -n "$un" ] && send "PR $PR: comments with no reply from you at start" "$un"
  fi
  printf '%s\n' "$cm" > "$STATE/comments"
  jira_record
  if [ ! -f "$STATE/threads" ]; then
    [ -n "$th" ] && send "PR $PR: unresolved review threads at start" "$th"
  else
    new=$(newlines "$STATE/threads" "$th")
    [ -n "$new" ] && send "PR $PR: unresolved review thread changed or new" "$new"
  fi
  printf '%s\n' "$th" > "$STATE/threads"
  changed merge "$ms" && send "PR $PR: merge state changed" "mergeStateStatus is now $ms. $url"
  if [ "$state" != OPEN ]; then
    ENDED=closed; [ "$state" = MERGED ] && ENDED=merged
    send "PR $PR is $state" "$url is $state. The watcher stops."; return 2
  fi
  return 0
}

pass_issue() { # one polling pass for an issue; same return codes as pass
  local v state url title labels assignees ci cm mine th new un
  v=$("$GH" issue view "$N" --repo "$R" --json state,title,labels,assignees,url) || { fail "gh issue view"; return 1; }
  state=$(jq -r .state <<<"$v") || { fail "jq"; return 1; }
  url=$(jq -r .url <<<"$v") || { fail "jq"; return 1; }
  title=$(jq -r '.title // ""' <<<"$v") || { fail "jq"; return 1; }
  labels=$(jq -r '[.labels[].name]|sort|join(", ")' <<<"$v") || { fail "jq"; return 1; }
  assignees=$(jq -r '[.assignees[].login]|sort|join(", ")' <<<"$v") || { fail "jq"; return 1; }
  ci=$(gha --paginate "repos/$OR/issues/$N/comments") || { fail "gh api issue comments"; return 1; }
  cm=$(jq -r --arg me "$LME" '.[]|select(.user.login|ascii_downcase!=$me)|"issue \(.id) \(.user.login) \(.created_at): \(.body[0:300]|gsub("\n";" "))"' <<<"$ci") || { fail "jq (issue comments)"; return 1; }
  mine=$(jq -r --arg me "$LME" '.[]|select(.user.login|ascii_downcase==$me)|.created_at' <<<"$ci" | sort | tail -1) || { fail "jq (issue comments)"; return 1; }
  jira_comments || return 1
  if [ -n "$OBS" ]; then
    jira_meta
    ITEM=$(jq -c --argjson cc "$(jq -s 'add|length' <<<"$ci" 2>/dev/null || echo 0)" --arg js "$JSTATUS" --arg jt "$JTITLE" \
      '{title:(.title // ""),url:.url,state:.state,labels:[.labels[].name],commentCount:$cc}+(if $js!="" then {jiraStatus:$js} else {} end)+(if $jt!="" then {jiraTitle:$jt} else {} end)' <<<"$v" 2>/dev/null) || ITEM='{}'
    [ -n "$ITEM" ] || ITEM='{}'
  fi

  changed labels "$labels" && send "Issue $N: labels changed" "Labels are now: ${labels:-none}. $url"
  changed assignees "$assignees" && send "Issue $N: assignees changed" "Assignees are now: ${assignees:-none}. $url"
  if [ -f "$STATE/comments" ]; then
    new=$(newlines "$STATE/comments" "$cm")
    [ -n "$new" ] && send "Issue $N: new comment" "$new"
  else
    un=$(unanswered "$cm" "$mine")
    [ -n "$un" ] && send "Issue $N: comments with no reply from you at start" "$un"
  fi
  printf '%s\n' "$cm" > "$STATE/comments"
  jira_record
  if [ "$state" != OPEN ]; then ENDED=closed; send "Issue $N is $state" "$url ($title) is $state. The watcher stops."; return 2; fi
  return 0
}

backoff_sleep() { # seconds to sleep: INTERVAL, or min(INTERVAL * 2^failures, 900) after failed passes with BACKOFF set
  if [ -n "$BACKOFF" ] && [ "$FAILS" -gt 0 ]; then awk -v i="$INTERVAL" -v n="$FAILS" 'BEGIN{s=i; for(k=0;k<n;k++){s*=2; if(s>=900){s=900;break}} if(s>900)s=900; printf "%s", s}'
  else printf '%s' "$INTERVAL"; fi
}

while true; do
  ERR=""
  if [ "$MODE" = issue ]; then pass_issue; rc=$?; else pass; rc=$?; fi
  case $rc in 1) FAILS=$((FAILS+1));; *) FAILS=0;; esac
  if [ $rc -eq 1 ]; then write_status false; else write_status true; fi
  [ $rc -eq 2 ] && exit 0
  if [ -n "$ONCE" ]; then exit $rc; fi
  d=$(backoff_sleep); INTERVAL_SEC=$INTERVAL
  sleep "$d"
done
