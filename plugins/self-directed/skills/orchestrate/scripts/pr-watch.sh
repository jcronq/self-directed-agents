#!/bin/bash
# pr-watch-api: 5
# Watches one PR, one issue (and optionally its Jira ticket) or a whole repo (REPO_WATCH=1) and turns each change into one wake mail.
# REPO_WATCH=1 with CONFLICT_CHECK=1 also trial-merges open PR pairs in a local bare repository and writes conflicts.json (see pr-watch.md).
# MENTIONS_WATCH=1 instead records the account's mentions, review requests and assignments (no mail, read-only).
# Usage: MAIL_BOX=<dir> REPO=owner/name PR=123 pr-watch.sh   (or ISSUE=45, or REPO_WATCH=1; see pr-watch.md for every variable)
# Bash 3.2 compatible (macOS default). Needs: gh (authenticated), jq, perl; python3 only when JIRA_API_SCRIPT is set; git 2.38 or newer only when CONFLICT_CHECK=1.
# A failed gh or jq call skips the whole pass: no mail, no state written, one line on stderr.
set -u
MENTIONS_WATCH=${MENTIONS_WATCH:-}
case "$MENTIONS_WATCH" in ""|1) ;; *) echo "pr-watch: MENTIONS_WATCH must be 1" >&2; exit 2;; esac
if [ -n "$MENTIONS_WATCH" ]; then
  for v in REPO PR ISSUE REPO_WATCH JIRA; do [ -z "${!v:-}" ] || { echo "pr-watch: MENTIONS_WATCH cannot be combined with $v" >&2; exit 2; }; done
  R=""
else
  R=${REPO:?set REPO=owner/name}
fi
REPO_WATCH=${REPO_WATCH:-}
case "$REPO_WATCH" in ""|1) ;; *) echo "pr-watch: REPO_WATCH must be 1" >&2; exit 2;; esac
if [ -n "$REPO_WATCH" ] && { [ -n "${PR:-}" ] || [ -n "${ISSUE:-}" ]; }; then echo "pr-watch: set PR, ISSUE or REPO_WATCH, only one" >&2; exit 2; fi
if [ -n "${PR:-}" ] && [ -n "${ISSUE:-}" ]; then echo "pr-watch: set PR or ISSUE, not both" >&2; exit 2; fi
if [ -n "$MENTIONS_WATCH" ]; then MODE=mentions; N=""
elif [ -n "$REPO_WATCH" ]; then MODE=repo; N=""
elif [ -n "${ISSUE:-}" ]; then MODE=issue; N=$ISSUE; else MODE=pr; N=${PR:-}; fi
[ "$MODE" = repo ] || [ "$MODE" = mentions ] || [ -n "$N" ] || { echo "pr-watch: set PR=<number> (or ISSUE=<number>, or REPO_WATCH=1)" >&2; exit 2; }
PR=$N
GH=${GH:-gh}                                               # the gh binary; point at a stub to simulate failures
if [ "$MODE" = mentions ]; then BOX=""
elif [ -n "${MAIL_BOX:-}" ]; then BOX=$MAIL_BOX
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
JIRA_DETECT=${JIRA_DETECT:-}                               # 1: PR mode, no JIRA: find the ticket key in the PR title, branch or body and confirm it with JIRA_API_SCRIPT
MENTIONS_REASONS=${MENTIONS_REASONS:-mention,review_requested,assign}; MENTIONS_SINCE=${MENTIONS_SINCE:-}   # mentions mode: notification reasons to record; ignore anything older
REPO_MAX_MAILS=${REPO_MAX_MAILS:-20}; REPO_MAX_ITEMS=${REPO_MAX_ITEMS:-10}   # repo mode: mails per pass, changed PRs inspected per pass
CONFLICT_CHECK=${CONFLICT_CHECK:-}; CONFLICT_OVERLAP=${CONFLICT_OVERLAP:-}   # repo mode: trial-merge open PR pairs; also list clean pairs that touch the same files
CONFLICT_MAX_PRS=${CONFLICT_MAX_PRS:-50}; CONFLICT_PAIRS_PER_PASS=${CONFLICT_PAIRS_PER_PASS:-50}; CONFLICT_MIRROR_MAX_MB=${CONFLICT_MIRROR_MAX_MB:-2000}
CONFLICT_FETCH_TIMEOUT=${CONFLICT_FETCH_TIMEOUT:-300}; CONFLICT_DIFF_MAX=${CONFLICT_DIFF_MAX:-60000}
CONFLICT_VIEWER_EVERY=${CONFLICT_VIEWER_EVERY:-50}; CONFLICT_GC_EVERY=${CONFLICT_GC_EVERY:-50}   # passes between the viewer lookup and between git gc runs
CONFLICT_REMOTE=${CONFLICT_REMOTE:-}                       # test seam: the git remote to fetch instead of https://<host>/<owner>/<repo>.git
bad() { # value -> true when it has a leading dash, whitespace, a control character or ".."
  case "$1" in -*|*..*) return 0;; esac
  [[ $1 =~ [[:space:][:cntrl:]] ]]
}
[ "$MODE" = mentions ] || { [[ $BOX == /* ]] && ! [[ $BOX =~ [[:cntrl:]] ]]; } || { echo "pr-watch: MAIL_BOX (or MAIL_ROOT/MAIL_TO) must be an absolute path with no control characters" >&2; exit 2; }
[ -z "${MAIL_TO:-}" ] || { ! bad "$MAIL_TO" && [[ $MAIL_TO != */* ]]; } || { echo "pr-watch: MAIL_TO must have no slash, whitespace, control characters, .. or leading dash" >&2; exit 2; }
[[ $MAIL_ABOUT =~ [[:cntrl:]] ]] && { echo "pr-watch: MAIL_ABOUT must not contain newlines or control characters" >&2; exit 2; }
[ -z "${STATE_DIR:-}" ] || { [[ $STATE_DIR == /* ]] && ! [[ $STATE_DIR =~ [[:cntrl:]] ]]; } || { echo "pr-watch: STATE_DIR must be an absolute path with no control characters" >&2; exit 2; }
[ "$MODE" = mentions ] || { [[ $R =~ ^[^/]+/[^/]+(/[^/]+)?$ ]] && ! bad "$R"; } || { echo "pr-watch: REPO must be OWNER/REPO or HOST/OWNER/REPO, no leading dash, whitespace, control characters or .." >&2; exit 2; }
if [ "$MODE" = mentions ]; then
  [[ $MENTIONS_REASONS =~ ^(mention|review_requested|assign|team_mention)(,(mention|review_requested|assign|team_mention))*$ ]] || { echo "pr-watch: MENTIONS_REASONS must be a comma list of mention, review_requested, assign, team_mention" >&2; exit 2; }
  [ -z "$MENTIONS_SINCE" ] || [[ $MENTIONS_SINCE =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || { echo "pr-watch: MENTIONS_SINCE must be an ISO time like 2026-12-01T00:00:00Z" >&2; exit 2; }
elif [ "$MODE" = repo ]; then
  [ -z "$JIRA" ] || { echo "pr-watch: JIRA cannot be used with REPO_WATCH" >&2; exit 2; }
  [[ $REPO_MAX_MAILS =~ ^[0-9]+$ ]] && [ $((10#$REPO_MAX_MAILS)) -ge 1 ] || { echo "pr-watch: REPO_MAX_MAILS must be digits, at least 1" >&2; exit 2; }
  [[ $REPO_MAX_ITEMS =~ ^[0-9]+$ ]] && [ $((10#$REPO_MAX_ITEMS)) -ge 1 ] || { echo "pr-watch: REPO_MAX_ITEMS must be digits, at least 1" >&2; exit 2; }
  REPO_MAX_MAILS=$((10#$REPO_MAX_MAILS)); REPO_MAX_ITEMS=$((10#$REPO_MAX_ITEMS))
  [[ $R =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "pr-watch: REPO must use only letters, digits, dot, underscore, dash and slash for REPO_WATCH" >&2; exit 2; }
else
  [[ $N =~ ^[0-9]+$ ]] || { echo "pr-watch: PR and ISSUE must be digits" >&2; exit 2; }
  N=$((10#$N)); PR=$N
fi
case "$CONFLICT_CHECK" in ""|1) ;; *) echo "pr-watch: CONFLICT_CHECK must be 1" >&2; exit 2;; esac
case "$CONFLICT_OVERLAP" in ""|1) ;; *) echo "pr-watch: CONFLICT_OVERLAP must be 1" >&2; exit 2;; esac
[ -z "$CONFLICT_CHECK" ] || [ "$MODE" = repo ] || { echo "pr-watch: CONFLICT_CHECK needs REPO_WATCH=1" >&2; exit 2; }
[ -z "$CONFLICT_OVERLAP" ] || [ -n "$CONFLICT_CHECK" ] || { echo "pr-watch: CONFLICT_OVERLAP needs CONFLICT_CHECK=1" >&2; exit 2; }
if [ -n "$CONFLICT_CHECK" ]; then
  for v in CONFLICT_MAX_PRS CONFLICT_PAIRS_PER_PASS CONFLICT_MIRROR_MAX_MB CONFLICT_FETCH_TIMEOUT CONFLICT_DIFF_MAX CONFLICT_VIEWER_EVERY CONFLICT_GC_EVERY; do
    [[ ${!v} =~ ^[0-9]{1,9}$ ]] && [ $((10#${!v})) -ge 1 ] || { echo "pr-watch: $v must be digits, at least 1" >&2; exit 2; }
    eval "$v=\$((10#\${$v}))"
  done
  [ -z "$CONFLICT_REMOTE" ] || { ! [[ $CONFLICT_REMOTE =~ [[:cntrl:]] ]] && [[ $CONFLICT_REMOTE == /* ]]; } || { echo "pr-watch: CONFLICT_REMOTE must be an absolute path with no control characters" >&2; exit 2; }
fi
[ -z "$JIRA" ] || [[ $JIRA =~ ^[A-Z][A-Z0-9_]+-[0-9]+$ ]] || { echo "pr-watch: JIRA must be a ticket key like ABC-123" >&2; exit 2; }
[[ $INTERVAL =~ ^[0-9]+(\.[0-9]+)?$ ]] && ! [[ $INTERVAL =~ ^0+(\.0+)?$ ]] || { echo "pr-watch: INTERVAL must be a number above 0 (digits, optional fraction)" >&2; exit 2; }
case "$JIRA_DETECT" in ""|1) ;; *) echo "pr-watch: JIRA_DETECT must be 1" >&2; exit 2;; esac
case "$DELIVERY" in wake|ambient) ;; *) echo "pr-watch: DELIVERY must be wake or ambient" >&2; exit 2;; esac
case "$WATCH_ROLE" in ""|review|contribute) ;; *) echo "pr-watch: WATCH_ROLE must be review or contribute" >&2; exit 2;; esac
OR=$R; HOSTN=""; case "$R" in */*/*) HOSTN=${R%%/*}; OR=${R#*/};; esac   # OWNER/REPO, and the GHE host when given
gha() { if [ -n "$HOSTN" ]; then "$GH" api --hostname "$HOSTN" "$@"; else "$GH" api "$@"; fi; }
ME=${ME:-$(gha user --jq .login 2>/dev/null)}              # your own GitHub login: its comments are not reported
[ -n "$ME" ] || { echo "pr-watch: set ME=<your GitHub login> (gh api user failed)" >&2; exit 2; }
if [ "$MODE" = mentions ]; then KIND=mentions; STATE=${STATE_DIR:-$HOME/.pr-watch}/state-mentions; LABEL=Mentions
elif [ "$MODE" = repo ]; then KIND=repo-update; STATE=${STATE_DIR:-$HOME/.pr-watch}/state-$(printf '%s' "$R" | tr '/' '_')-repo; LABEL=$OR
elif [ "$MODE" = issue ]; then KIND=issue-update; STATE=${STATE_DIR:-$HOME/.pr-watch}/state-$(printf '%s' "$R" | tr '/' '_')-issue-$N; LABEL="Issue $N"
else KIND=pr-update; STATE=${STATE_DIR:-$HOME/.pr-watch}/state-$(printf '%s' "$R" | tr '/' '_')-$PR; LABEL="PR $N"; fi
[ "$MODE" != pr ] || [ -n "$OBSERVE" ] || [ -n "$WATCH_ID" ] || [ -n "$SINGLE" ] && OBS=1 || OBS=""
if [ "$MODE" = mentions ]; then mkdir -p "$STATE" || exit 2; else mkdir -p "$STATE" "$BOX/tmp" "$BOX/$DELIVERY" || exit 2; fi
DETECT=""; JDET=""; [ "$JIRA_DETECT" = 1 ] && [ "$MODE" = pr ] && [ -z "$JIRA" ] && [ -n "$JIRA_API_SCRIPT" ] && DETECT=1
if [ -n "$DETECT" ]; then # a key found by an earlier run is used from the start; the file is read only with JIRA_DETECT=1
  JDET=$(head -1 "$STATE/jira-detected" 2>/dev/null); [[ $JDET =~ ^[A-Z][A-Z0-9]{1,9}-[1-9][0-9]{0,6}$ ]] || JDET=""
  [ -z "$JDET" ] || JIRA=$JDET
fi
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
  wjson "$STATE/watch.json" "$(jq -n --arg kind "$MODE" --arg repo "$R" --arg n "$N" --arg jira "$JIRA" --arg box "$BOX" --arg about "$MAIL_ABOUT" \
    --arg del "$DELIVERY" --argjson iv "$INTERVAL" --argjson pid $$ --arg st "$STARTED" --arg wid "$WATCH_ID" --arg role "$WATCH_ROLE" \
    '{v:1,kind:$kind}+(if $repo!="" then {repo:$repo} else {} end)+(if $n!="" then {number:($n|tonumber)} else {} end)+(if $jira!="" then {jira:$jira} else {} end)+(if $box!="" then {mailBox:$box} else {} end)+(if $about!="" then {about:$about} else {} end)+(if $role!="" then {role:$role} else {} end)+{delivery:$del,intervalSec:$iv,pid:$pid,startedAt:$st}+(if $wid!="" then {watchId:$wid} else {} end)')"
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
jira_detect() { # PR json: with JIRA_DETECT=1 and no key yet, confirm candidates (title, then branch, then body) with the Jira script; sets JDET and JIRA; never fails the pass
  local f="$STATE/jira-detect" now c st asked=0 cands
  [ -n "$DETECT" ] && [ -z "$JDET" ] || return 0
  cands=$(jq -r '[.title,.headRefName,.body]|map(select(type=="string")|[scan("(?<![A-Za-z0-9_])[A-Z][A-Z0-9]{1,9}-[1-9][0-9]{0,6}(?![A-Za-z0-9_])")]|.[])|reduce .[] as $k ([]; if index($k) then . else .+[$k] end)|.[]' <<<"$1" 2>/dev/null) || return 0
  now=$(date +%s)
  while IFS= read -r c; do
    [[ $c =~ ^[A-Z][A-Z0-9]{1,9}-[1-9][0-9]{0,6}$ ]] || continue
    st=$(grep "^$c no " "$f" 2>/dev/null | tail -1 | cut -d' ' -f3)
    if [[ $st =~ ^[0-9]+$ ]] && [ $((now - st)) -lt 3600 ]; then continue; fi
    [ "$asked" -lt 3 ] || break
    asked=$((asked+1))
    if python3 "$JIRA_API_SCRIPT" get "/rest/api/3/issue/$c?fields=summary" 2>/dev/null | jq -e '.fields|type=="object"' >/dev/null 2>&1; then
      wfile "$STATE/jira-detected" "$c"; JDET=$c; JIRA=$c; return 0
    fi
    printf '%s no %s\n' "$c" "$now" >> "$f" 2>/dev/null
  done <<<"$cands"
  return 0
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
  local fields=state,headRefOid,mergeable,reviewDecision,statusCheckRollup,url,mergeStateStatus,title,isDraft
  [ "$JIRA_DETECT" = 1 ] && fields=$fields,body,headRefName
  v=$("$GH" pr view "$PR" --repo "$R" --json "$fields") || { fail "gh pr view"; return 1; }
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
  jira_detect "$v"
  jira_comments || return 1
  # comments by anyone but ME (lines are "<login>\t<text>")
  cm=$(printf '%s\n%s\n%s\n' "$cm_i" "$cm_l" "$cm_r" | grep -v '^$' | awk -F'\t' -v me="$LME" '$1!=me{print $2}')
  mine=$(printf '%s\n%s\n%s\n' "$mine_i" "$mine_l" "$mine_r" | grep -v '^$' | sort | tail -1)
  if [ -n "$OBS" ]; then
    jira_meta
    csum=$(jq -r '[.statusCheckRollup[]|(.conclusion // .status)] as $c|if ($c|length)==0 then "none" elif any($c[];.=="FAILURE" or .=="CANCELLED" or .=="TIMED_OUT" or .=="ERROR" or .=="ACTION_REQUIRED" or .=="STARTUP_FAILURE") then "failing" elif any($c[];.=="IN_PROGRESS" or .=="QUEUED" or .=="PENDING" or .=="WAITING" or .=="REQUESTED" or .=="") then "running" else "passing" end' <<<"$v" 2>/dev/null) || csum=""
    ITEM=$(jq -c --arg review "$review" --arg ms "$ms" --arg checks "$csum" --argjson cc "$(printf '%s\n' "$cm" | grep -vc '^$')" --arg js "$JSTATUS" --arg jt "$JTITLE" --arg jd "$JDET" \
      '{title:.title,url:.url,state:.state,draft:(.isDraft // false),commentCount:$cc,review:$review,mergeState:$ms}+(if $checks!="" then {checks:$checks} else {} end)+(if $js!="" then {jiraStatus:$js} else {} end)+(if $jt!="" then {jiraTitle:$jt} else {} end)+(if $jd!="" then {jiraDetected:$jd} else {} end)' <<<"$v" 2>/dev/null) || ITEM='{}'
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

iso_add() { # ISO time, seconds -> the ISO time shifted by that many seconds (UTC)
  perl -MTime::Local=timegm -MPOSIX=strftime -e '$ARGV[0]=~/^(\d+)-(\d+)-(\d+)T(\d+):(\d+):(\d+)Z$/ or exit 1; print strftime("%Y-%m-%dT%H:%M:%SZ", gmtime(timegm($6,$5,$4,$3,$2-1,$1)+$ARGV[1]))' "$1" "$2"
}
server_time() { # the Date header of one cheap call as an ISO time; only used when a first pass sees no item at all
  gha -i "repos/$OR" 2>/dev/null | perl -e '%m=(Jan=>1,Feb=>2,Mar=>3,Apr=>4,May=>5,Jun=>6,Jul=>7,Aug=>8,Sep=>9,Oct=>10,Nov=>11,Dec=>12); while(<STDIN>){ if(/^Date:\s*\w+,\s*(\d+)\s+(\w+)\s+(\d+)\s+(\d+):(\d+):(\d+)/i && $m{$2}){ printf "%04d-%02d-%02dT%02d:%02d:%02dZ\n",$3,$m{$2},$1,$4,$5,$6; exit 0 } } exit 1'
}
wfile() { # file, content: temp file then rename
  local tmp="$1.tmp.$$"; { printf '%s\n' "$2" > "$tmp" && mv "$tmp" "$1"; } 2>/dev/null || rm -f "$tmp" 2>/dev/null
  return 0
}

repo_first() { # the first pass: record every open item silently, mail nothing
  local l lines since
  l=$(gha --paginate "repos/$OR/issues?state=open&per_page=100") || { fail "gh api issues"; return 1; }
  l=$(jq -s 'add // []' <<<"$l") || { fail "jq (issues)"; return 1; }
  lines=$(jq -r '.[]|"\(if .pull_request then "pr" else "issue" end) \(.number) \(.state|ascii_upcase) -"' <<<"$l") || { fail "jq (issues)"; return 1; }
  since=$(jq -r 'map(.updated_at)|max // empty' <<<"$l") || { fail "jq (issues)"; return 1; }
  [ -n "$since" ] || since=$(server_time) || { fail "gh api (server time)"; return 1; }
  wfile "$STATE/items" "$lines"; wfile "$STATE/base" "$since"; wfile "$STATE/since" "$since"
  return 0
}

REPO_JQ=$(cat <<'JQ'
def lg: (.user.login // "ghost");
def txt: (.body // "")|gsub("[[:cntrl:]]+";" ")|.[0:300];
def one: gsub("[[:cntrl:]]+";" ")|.[0:200];
def inum(f): (try (f|capture("/(?<n>[0-9]+)$").n|tonumber) catch 0);
($seen|map({key:.,value:true})|from_entries) as $S
| ($items|map({key:(.n|tostring),value:.})|from_entries) as $IM
| (($L[0]|map(select(.pull_request==null)|{t:"issue",n:.number,s:(.state|ascii_upcase),h:"-",c:.created_at,u:.updated_at,title:(.title // "")}))
   + ($D[0]|map({t:"pr",n:.number,s:(if .merged then "MERGED" else (.state|ascii_upcase) end),h:(.head.sha[0:7]),c:.created_at,u:.updated_at,title:(.title // "")}))
   | sort_by(.u)) as $rec
| ($rec|map({key:(.n|tostring),value:.})|from_entries) as $RM
| ($rec|map(. as $r | $IM[($r.n|tostring)] as $old
    | (if $old==null then (if $r.c>$base then [{e:(if $r.t=="pr" then "new PR" else "new issue" end)}] else [] end)
       else ((if $old.s!=$r.s then [{e:(if $r.s=="OPEN" then "reopened" elif $r.s=="MERGED" then "merged" else "closed" end)}] else [] end)
             + (if $r.t=="pr" and $old.h!="-" and $old.h!=$r.h then [{e:"new commit"}] else [] end)) end)
    | map(. + {n:$r.n,t:$r.t,u:$r.u,o:0,title:$r.title,lines:[]})) | add // []) as $ev
| ($C1[0]|map(select((lg|ascii_downcase)!=$me and .created_at>$base and ($S["issue \(.id)"]|not))
    | {n:inum(.issue_url),k:"issue \(.id)",u:.created_at,line:"issue \(.id) \(lg) \(.created_at): \(txt)"})|map(select(.n>0))) as $cc1
| ($C2[0]|map(select((lg|ascii_downcase)!=$me and .created_at>$base and ($S["inline \(.id)"]|not))
    | {n:inum(.pull_request_url),k:"inline \(.id)",u:.created_at,line:"inline \(.id) \(lg) \(.created_at) \(.path):\(.line // .original_line // 0): \(txt)"})|map(select(.n>0))) as $cc2
| ($RV[0]|map(.n as $n|.reviews[]|select((lg|ascii_downcase)!=$me and .state!="PENDING" and (.submitted_at // "")>$base and ($S["review \(.id)"]|not))
    | {n:$n,k:"review \(.id)",u:.submitted_at,line:"review \(.id) \(lg) \(.submitted_at) \(.state): \(txt)"})) as $rvs
| def grp($e;$o): group_by(.n)|map({e:$e,n:.[0].n,u:(map(.u)|max),o:$o,lines:map(.line)});
  ($ev + (($cc1+$cc2)|grp("new comment";1)) + ($rvs|grp("new review";2))
   | map(. as $x | $RM[($x.n|tostring)] as $r | $IM[($x.n|tostring)] as $i
         | . + {t:($x.t // $r.t // $i.t // "issue"),title:($x.title // $r.title // "")})
   | sort_by([.u,.n,.o])) as $mails
| ($rec|map({t,n,s,h})) as $upd
| ((($items|map(. as $x|select(($upd|any(.n==$x.n))|not))) + $upd) as $all
   | (($all|map(select(.s=="OPEN"))) + ($all|map(select(.s!="OPEN"))|.[-500:]))) as $newitems
| {mails:($mails|map(. as $m | {subject:"\($label) #\($m.n): \($m.e)",
     body:(([$web+"/"+(if $m.t=="pr" then "pull" else "issues" end)+"/"+($m.n|tostring)]
            + (if $m.title!="" then ["Title: "+($m.title|one)] else [] end) + $m.lines)|join("\n"))})),
   items:($newitems|map("\(.t) \(.n) \(.s) \(.h)")),
   seen:(($seen + ([$cc1[],$cc2[],$rvs[]]|map(.k)))|.[-5000:]),
   maxu:([$L[0][].updated_at,$C1[0][].updated_at,$C2[0][].updated_at]|max)}
JQ
)

repo_later() { # a later pass: what changed since the last one
  local since base q l c1 c2 cand n i=0 det rv out total rest web ms W
  since=$(cat "$STATE/since") || { fail "read since"; return 1; }
  base=$(cat "$STATE/base" 2>/dev/null) || base=$since
  q=$(iso_add "$since" -60) || { fail "date arithmetic"; return 1; }
  W=$(mktemp -d "$STATE/work.XXXXXX") || { fail "mktemp"; return 1; }
  l=$(gha --paginate "repos/$OR/issues?state=all&sort=updated&direction=asc&since=$q&per_page=100") || { rm -rf "$W"; fail "gh api issues"; return 1; }
  c1=$(gha --paginate "repos/$OR/issues/comments?since=$q&per_page=100") || { rm -rf "$W"; fail "gh api issue comments"; return 1; }
  c2=$(gha --paginate "repos/$OR/pulls/comments?since=$q&per_page=100") || { rm -rf "$W"; fail "gh api inline comments"; return 1; }
  jq -s 'add // []' <<<"$l" > "$W/l" && jq -s 'add // []' <<<"$c1" > "$W/c1" && jq -s 'add // []' <<<"$c2" > "$W/c2" || { rm -rf "$W"; fail "jq (lists)"; return 1; }
  cand=$({ cat "$STATE/pending" 2>/dev/null; jq -r '.[]|select(.pull_request)|.number' "$W/l"; } | grep -E '^[0-9]+$' | awk '!s[$0]++')
  : > "$W/det"; : > "$W/rev"; : > "$W/pending"
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    if [ "$i" -ge "$REPO_MAX_ITEMS" ]; then echo "$n" >> "$W/pending"; continue; fi
    i=$((i+1))
    det=$(gha "repos/$OR/pulls/$n" 2>"$W/err") || { grep -q 'HTTP 404' "$W/err" && continue; cat "$W/err" >&2; rm -rf "$W"; fail "gh api pull $n"; return 1; }
    rv=$(gha --paginate "repos/$OR/pulls/$n/reviews" 2>"$W/err") || { grep -q 'HTTP 404' "$W/err" && continue; cat "$W/err" >&2; rm -rf "$W"; fail "gh api reviews"; return 1; }
    printf '%s\n' "$det" | jq -c . >> "$W/det" || { rm -rf "$W"; fail "jq (pull $n)"; return 1; }
    printf '%s\n' "$rv" | jq -s -c --argjson n "$n" '{n:$n,reviews:(add // [])}' >> "$W/rev" || { rm -rf "$W"; fail "jq (reviews)"; return 1; }
  done <<<"$cand"
  web="https://${HOSTN:-github.com}/$OR"
  jq -s . "$W/det" > "$W/d" && jq -s . "$W/rev" > "$W/r" || { rm -rf "$W"; fail "jq (pulls)"; return 1; }
  jq -R -s 'split("\n")|map(select(length>0))' "$STATE/seen" > "$W/seen" 2>/dev/null || echo '[]' > "$W/seen"
  { jq -R -s 'split("\n")|map(select(length>0)|split(" ")|{t:.[0],n:(.[1]|tonumber),s:.[2],h:.[3]})' "$STATE/items" > "$W/items"; } 2>/dev/null || echo '[]' > "$W/items"
  out=$(jq -n --slurpfile L "$W/l" --slurpfile C1 "$W/c1" --slurpfile C2 "$W/c2" --slurpfile D "$W/d" --slurpfile RV "$W/r" \
    --slurpfile seen_ "$W/seen" --slurpfile items_ "$W/items" --arg base "$base" --arg me "$LME" --arg label "$LABEL" --arg web "$web" \
    '$seen_[0] as $seen | $items_[0] as $items | '"$REPO_JQ") || { rm -rf "$W"; fail "jq (repo pass)"; return 1; }
  total=$(jq '.mails|length' <<<"$out")
  while IFS= read -r m; do
    send "$(jq -r .subject <<<"$m")" "$(jq -r .body <<<"$m")"
  done < <(jq -c --argjson k "$REPO_MAX_MAILS" '.mails[0:$k][]' <<<"$out")
  rest=$((total - REPO_MAX_MAILS))
  [ "$rest" -gt 0 ] && send "$LABEL: $rest more updates" "$rest more updates in $LABEL were not mailed; open $web"
  wfile "$STATE/items" "$(jq -r '.items[]' <<<"$out")"; wfile "$STATE/seen" "$(jq -r '.seen[]' <<<"$out")"
  cp "$W/pending" "$STATE/pending" 2>/dev/null
  ms=$(jq -r '.maxu // empty' <<<"$out"); [ -n "$ms" ] && [[ $ms > $since ]] && wfile "$STATE/since" "$ms"
  rm -rf "$W"
  return 0
}
# --- conflict check (CONFLICT_CHECK=1, repo mode): trial merges of open PR pairs in a bare mirror, written to conflicts.json.
# Every failure is recorded in conflicts.json and never fails the repo pass. Nothing is checked out; git only fetches objects.
CPASS=0; CVIEWER=""; CGITV=""; CPRS_FULL='{"prs":[],"skipped":0}'; CPRS_ALL='[]'; CPRS_OUT='[]'; CSKIP=0; CCHECKED=0; CQUEUED=0; CBYTES=""
LOGIN_RE='^[A-Za-z0-9][A-Za-z0-9-]*(_[A-Za-z0-9]+)?(\[bot\])?$'   # a GitHub login: an EMU one ends in _shortcode; login_ok caps the name at 39

CPR_JQ=$(cat <<'JQ'
def okbase: type=="string" and length>=1 and length<=100 and test("\\A[A-Za-z0-9._/+-]+\\z")
  and (test("\\A-|\\.\\.|//|\\A/|/\\z|\\.lock(/|\\z)|(\\A|/)\\.|\\.\\z")|not);
def okname: type=="string" and test("\\A(?![^\\[]{40})[A-Za-z0-9][A-Za-z0-9-]*(?:_[A-Za-z0-9]+)?(?:\\[bot\\])?\\z");
def txt($n): if type=="string" then gsub("[[:cntrl:]]+";" ")|.[0:$n] else "" end;
(if type=="array" then . else error("not an array") end)
| [ .[] | select(type=="object")
    | select((.number|type)=="number" and .number>=1 and .number<=9999999 and .number==(.number|floor))
    | select((.head|type)=="object" and (.head.sha|type)=="string" and (.head.sha|test("\\A[0-9a-f]{40}\\z")))
    | select((.base|type)=="object" and (.base.ref|okbase))
    | (try .user.login catch null) as $lg
    | {n:.number,head:.head.sha,base:.base.ref,draft:(.draft==true),author:(if ($lg|okname) then $lg else null end),
       title:((.title // "")|txt(200)),body:((.body // "")|txt(1000)),updated:(if (.updated_at|type)=="string" then .updated_at else "" end)} ]
| unique_by(.n) | sort_by(.updated) | reverse
| {prs:.[0:$max],skipped:((length-$max)|if .<0 then 0 else . end)}
JQ
)

CNEED_JQ=$(cat <<'JQ'
def key: "\(.a)-\(.b)";
($dirty|map({key:tostring,value:true})|from_entries) as $D
| ($queue|to_entries|map({key:.value,value:.key})|from_entries) as $Q
| ($have|map({key:.,value:true})|from_entries) as $H
| ($recs|map({key:key,value:.})|from_entries) as $R
| [ range(0;$prs|length) as $i | range($i+1;$prs|length) as $j
    | $prs[$i] as $x | $prs[$j] as $y | select($x.base==$y.base)
    | (if $x.n<$y.n then [$x,$y] else [$y,$x] end) as $q
    | {a:$q[0].n,b:$q[1].n,aHead:$q[0].head,bHead:$q[1].head,base:$x.base} ] as $W
| def sat: . as $w | $R[$w|key] as $r
    | $r!=null and ($r.kind=="conflict" or $r.kind=="disjoint" or ($r.kind=="clean" and $ov!="1")
        or ($r.kind=="overlap" and ($ov!="1" or ($H["\($w.a)-\($w.b)-\($w.aHead[0:7])-\($w.bHead[0:7])"]==true))));
  {total:($W|length),done:($W|map(select(sat))|length),
   todo:($W|map(select(sat|not))|sort_by([(($D[(.a|tostring)]==true) or ($D[(.b|tostring)]==true)|not),($Q[key] // 1e9)]))}
JQ
)

CVALID_JQ='($prs|map({key:(.n|tostring),value:.})|from_entries) as $P
  | [ .[] | select(($P[(.a|tostring)]) as $x | ($P[(.b|tostring)]) as $y | $x!=null and $y!=null and $x.head==.aHead and $y.head==.bHead and $x.base==$y.base) ]'

cmsg() { printf '%s' "$1" | tr -c '[:print:]' ' ' | sed -E 's/gh[pousr]_[A-Za-z0-9_]+/***/g; s#://[^/@ ]*@#://#g' | cut -c1-160; }
cenc() { printf '%s' "${1//\//%2F}"; }
cgit() { GIT_TERMINAL_PROMPT=0 git -C "$STATE/mirror.git" "$@"; }
cgit_ok() { # sets CGITV; true when git is 2.38 or newer
  local v ma mi
  v=$(git --version 2>/dev/null) || return 1
  [[ $v =~ ^git\ version\ ([0-9]+)\.([0-9]+)(\.[0-9]+)? ]] || return 1
  ma=$((10#${BASH_REMATCH[1]})); mi=$((10#${BASH_REMATCH[2]})); CGITV=${BASH_REMATCH[1]}.${BASH_REMATCH[2]}${BASH_REMATCH[3]}
  [ "$ma" -gt 2 ] || { [ "$ma" -eq 2 ] && [ "$mi" -ge 38 ]; }
}
login_ok() { local b=${1%\[bot\]}; [ "${#b}" -le 39 ] && [[ $1 =~ $LOGIN_RE ]]; }
cviewer() { local v; v=$(gha user --jq .login 2>/dev/null) && login_ok "$v" && CVIEWER=$v; return 0; }
cvalid() { # the recorded pairs that still match the current open PRs (same heads, same base), as a JSON array
  [ -f "$STATE/conflicts/pairs" ] || { echo '[]'; return 0; }
  jq -sc --argjson prs "$CPRS_ALL" "$CVALID_JQ" "$STATE/conflicts/pairs" 2>/dev/null || echo '[]'
}
cwrite() { # ok(true|false), error: write conflicts.json from this pass's values; never fails
  local pairs
  pairs='[]'
  [ ! -f "$STATE/conflicts/pairs" ] || pairs=$(jq -sc --argjson prs "$CPRS_ALL" --arg ov "$CONFLICT_OVERLAP" "$CVALID_JQ"' | map(select(.kind=="conflict" or (.kind=="overlap" and $ov=="1")) | {a,b,aHead,bHead,kind,files:(.files[0:200]),at}) | sort_by([.a,.b])' "$STATE/conflicts/pairs" 2>/dev/null) || pairs='[]'
  [ -n "$pairs" ] || pairs='[]'
  wjson "$STATE/conflicts.json" "$(jq -nc --arg ts "$(iso)" --argjson ok "$1" --arg err "$2" --arg git "$CGITV" --arg viewer "$CVIEWER" --argjson prs "$CPRS_OUT" --argjson skipped "$CSKIP" --argjson pairs "$pairs" --argjson checked "$CCHECKED" --argjson queued "$CQUEUED" --arg bytes "$CBYTES" \
    '{v:1,ts:$ts,ok:$ok}+(if $ok then {} else {error:$err} end)+(if $git!="" then {git:$git} else {} end)+{prs:$prs,skippedPrs:$skipped,pairs:$pairs,checked:$checked,queued:$queued}+(if $bytes!="" then {mirrorBytes:($bytes|tonumber)} else {} end)+(if $viewer!="" then {viewer:$viewer} else {} end)')"
}
csize() { # sets CBYTES from du of the mirror
  local k; k=$(du -sk "$STATE/mirror.git" 2>/dev/null | cut -f1); [[ $k =~ ^[0-9]+$ ]] || k=0; CBYTES=$((k * 1024))
}
cover() { csize; [ "$CBYTES" -gt $((CONFLICT_MIRROR_MAX_MB * 1048576)) ]; }
cgc() { cgit -c gc.autoDetach=false gc --prune=now --quiet >/dev/null 2>&1; return 0; }
ccap() { # true while the mirror is over the cap after a gc (the gc runs first, then the size is read again)
  cover || return 1
  cgc; cover
}
cclean() { # delete refs/pr/* and refs/base/* that are not in the current set (fetch --prune does not remove them)
  local keep r
  keep=$(jq -r '.[]|"refs/pr/\(.n)","refs/base/\(.base|gsub("/";"%2F"))"' <<<"$CPRS_ALL" | sort -u)
  while IFS= read -r r; do
    [[ $r =~ ^refs/(pr/[0-9]+|base/[A-Za-z0-9._%+-]+)$ ]] || continue
    printf '%s\n' "$keep" | grep -qxF -- "$r" || cgit update-ref -d "$r" >/dev/null 2>&1
  done < <(cgit for-each-ref --format='%(refname)' refs/pr refs/base 2>/dev/null)
  return 0
}
cnames() { # stdin: NUL-separated names (skip the first record with $1=1); prints the safe ones, one per line
  perl -e 'local $/; binmode STDIN; my @r=split(/\0/,<STDIN>,-1); shift @r if $ARGV[0]; for (@r){ last if $_ eq "" ; next if /[\x00-\x1f\x7f]/ || /^-/ || /\.\./ || length($_)>500; print "$_\n"; }' "$1"
}
cchanged() { # n, base, out file: the files PR n changed since its merge base with the base, sorted, one per line
  local mb; mb=$(cgit merge-base "refs/base/$(cenc "$2")" "refs/pr/$1" 2>/dev/null) || return 1
  [[ $mb =~ ^[0-9a-f]{40}$ ]] || return 1
  GIT_LITERAL_PATHSPECS=1 cgit diff --name-only -z --no-ext-diff --no-textconv --no-renames "$mb" "refs/pr/$1" -- > "$3.raw" 2>/dev/null || return 1
  cnames 0 < "$3.raw" | sort -u > "$3"; rm -f "$3.raw"
}
cside() { # n, base, files file, out file: the diff of the shared files for PR n, cut to CONFLICT_DIFF_MAX; sets CTRUNC
  local mb args=() f raw="$4.raw"
  mb=$(cgit merge-base "refs/base/$(cenc "$2")" "refs/pr/$1" 2>/dev/null) || return 1
  while IFS= read -r f; do args+=("$f"); done < <(head -200 "$3")
  GIT_LITERAL_PATHSPECS=1 cgit diff -U5 --no-ext-diff --no-textconv --no-renames "$mb" "refs/pr/$1" -- "${args[@]}" > "$raw.0" 2>/dev/null || return 1
  tr -d '\0' < "$raw.0" > "$raw"; rm -f "$raw.0"
  CTRUNC=false
  if [ "$(wc -c < "$raw" | tr -d ' ')" -gt "$CONFLICT_DIFF_MAX" ]; then CTRUNC=true; fi
  head -c "$CONFLICT_DIFF_MAX" "$raw" > "$4"; rm -f "$raw"
  return 0
}
cpair() { # a b aHead bHead base: trial-merge one pair and append its record to conflicts/pairs.new; 1 on a pair error
  local a=$1 b=$2 ah=$3 bh=$4 base=$5 CD="$STATE/conflicts" rc kind=clean files='[]' ta tb pa pb of
  GIT_TERMINAL_PROMPT=0 git -C "$STATE/mirror.git" merge-tree --write-tree -z --name-only --no-messages "refs/pr/$a" "refs/pr/$b" > "$CD/mt.out" 2>/dev/null; rc=$?
  case $rc in
    0) ;;
    1) kind=conflict; files=$(cnames 1 < "$CD/mt.out" | jq -Rn '[inputs]|unique|.[0:200]') || return 1;;
    *) return 1;;
  esac
  if [ "$kind" = clean ] && [ -n "$CONFLICT_OVERLAP" ]; then
    cchanged "$a" "$base" "$CD/side.a" && cchanged "$b" "$base" "$CD/side.b" || return 1
    comm -12 "$CD/side.a" "$CD/side.b" > "$CD/side.shared"
    if [ -s "$CD/side.shared" ]; then
      kind=overlap; files=$(jq -Rn '[inputs]|.[0:200]' < "$CD/side.shared") || return 1
      mkdir -p "$STATE/overlap" || return 1
      cside "$a" "$base" "$CD/side.shared" "$CD/diff.a" || return 1; ta=$CTRUNC
      cside "$b" "$base" "$CD/side.shared" "$CD/diff.b" || return 1; tb=$CTRUNC
      pa=$(jq -c --argjson n "$a" '.prs[]|select(.n==$n)' <<<"$CPRS_FULL"); pb=$(jq -c --argjson n "$b" '.prs[]|select(.n==$n)' <<<"$CPRS_FULL")
      of="$STATE/overlap/$a-$b-${ah:0:7}-${bh:0:7}.json"
      wjson "$of" "$(jq -nc --argjson pa "$pa" --argjson pb "$pb" --argjson files "$files" --rawfile da "$CD/diff.a" --rawfile db "$CD/diff.b" --argjson ta "$ta" --argjson tb "$tb" \
        '{v:1,files:$files,a:{n:$pa.n,head:$pa.head,title:$pa.title,body:$pa.body,diff:$da,truncated:$ta},b:{n:$pb.n,head:$pb.head,title:$pb.title,body:$pb.body,diff:$db,truncated:$tb}}')"
      [ -s "$of" ] || return 1
    else kind=disjoint; fi
  fi
  jq -nc --argjson a "$a" --argjson b "$b" --arg ah "$ah" --arg bh "$bh" --arg kind "$kind" --argjson files "$files" --arg at "$(iso)" \
    '{a:$a,b:$b,aHead:$ah,bHead:$bh,kind:$kind,files:$files,at:$at}' >> "$CD/pairs.new" || return 1
}
cfetch() { # fetch the bases and PR heads of the pairs about to be checked, 10 PR refs a batch, size-checked between batches; 1 and CERR on failure
  local specs="" n i=0 batch=() remote proto=() base
  remote=${CONFLICT_REMOTE:-https://${HOSTN:-github.com}/$OR.git}
  if [ -n "$CONFLICT_REMOTE" ]; then proto=(-c protocol.allow=never -c protocol.file.allow=always); else proto=(-c protocol.allow=never -c protocol.https.allow=always); fi
  for base in $(jq -r '[.[].base]|unique[]' <<<"$1"); do batch+=("+refs/heads/$base:refs/base/$(cenc "$base")"); done
  for n in $(jq -r '[.[]|.a,.b]|unique[]' <<<"$1"); do
    batch+=("+refs/pull/$n/head:refs/pr/$n"); i=$((i+1))
    if [ $((i % 10)) -eq 0 ]; then cfetch_one || return 1; batch=(); fi
  done
  [ "${#batch[@]}" -eq 0 ] || cfetch_one || return 1
  return 0
}
cfetch_one() { # fetches the refspecs in $batch (and $proto, $remote); checks the size after
  local err="$STATE/conflicts/fetch.err"
  GIT_TERMINAL_PROMPT=0 perl -e 'alarm shift @ARGV; exec @ARGV' "$CONFLICT_FETCH_TIMEOUT" git "${proto[@]}" -c credential.helper= -c "credential.helper=!'$GH' auth git-credential" -c gc.auto=0 \
    -C "$STATE/mirror.git" fetch --no-tags --prune --quiet -- "$remote" "${batch[@]}" 2>"$err" >/dev/null || { CERR="fetch failed: $(cmsg "$(tail -1 "$err" 2>/dev/null)")"; return 1; }
  if ccap; then CERR="mirror over $CONFLICT_MIRROR_MAX_MB MB"; return 1; fi
  return 0
}

cpass_run() {
  local CD="$STATE/conflicts" M="$STATE/mirror.git" list sel dirty queue have need todo rest total done_n a b ah bh base nnew=0 errs="" v CERR="" cap=$CONFLICT_PAIRS_PER_PASS exp r
  mkdir -p "$CD" || return 0
  if ! cgit_ok; then cwrite false "needs git 2.38 or newer"; return 0; fi
  if [ "$CPASS" -eq 0 ]; then v=$(jq -r '.viewer // empty' "$STATE/conflicts.json" 2>/dev/null); login_ok "$v" && CVIEWER=$v; fi
  [ $((CPASS % CONFLICT_VIEWER_EVERY)) -ne 0 ] || cviewer
  list=$(gha --paginate "repos/$OR/pulls?state=open&per_page=100") && list=$(jq -s 'add // []' <<<"$list") \
    && sel=$(jq -c --argjson max "$CONFLICT_MAX_PRS" "$CPR_JQ" <<<"$list") || { echo "pr-watch: conflict check: gh api pulls failed" >&2; cwrite false "gh api pulls failed"; return 0; }
  CPRS_FULL=$sel
  CPRS_ALL=$(jq -c '.prs|map({n,head,base})' <<<"$sel") || { cwrite false "jq (pulls) failed"; return 0; }
  CPRS_OUT=$(jq -c '.prs|map({n,head,base}+(if .draft then {draft:true} else {} end)+(if .author then {author} else {} end))' <<<"$sel")
  CSKIP=$(jq -r '.skipped' <<<"$sel")
  dirty=$(jq -c --arg old "$(cat "$CD/prs" 2>/dev/null)" '($old|split("\n")|map(capture("^(?<n>[0-9]+) (?<r>.*)$")?)|map({key:.n,value:.r})|from_entries) as $O | map(select($O[(.n|tostring)] != (.head+" "+.base)))|map(.n)' <<<"$CPRS_ALL")
  queue=$(jq -Rsc 'split("\n")|map(select(test("\\A[0-9]+-[0-9]+\\z")))' 2>/dev/null < "$CD/queue") || queue='[]'
  have=$(find "$STATE/overlap" -maxdepth 1 -type f -name '*.json' 2>/dev/null | sed 's#.*/##; s#\.json$##' | jq -Rsc 'split("\n")|map(select(length>0))')
  need=$(jq -nc --argjson prs "$CPRS_ALL" --argjson recs "$(cvalid)" --argjson dirty "$dirty" --argjson queue "$queue" --argjson have "$have" --arg ov "$CONFLICT_OVERLAP" "$CNEED_JQ") \
    || { cwrite false "jq (pairs) failed"; return 0; }
  total=$(jq -r .total <<<"$need"); done_n=$(jq -r .done <<<"$need")
  todo=$(jq -c --argjson k "$cap" '.todo[0:$k]' <<<"$need"); rest=$(jq -r --argjson k "$cap" '.todo[$k:][]|"\(.a)-\(.b)"' <<<"$need")
  CCHECKED=$done_n; CQUEUED=$((total - done_n))
  if [ "$(jq length <<<"$todo")" -gt 0 ] && [ ! -d "$M" ]; then
    git init --bare --quiet --template= "$M" >/dev/null 2>&1 || { cwrite false "git init failed"; return 0; }
  fi
  if [ -d "$M" ]; then
    cclean
    if [ $((CPASS % CONFLICT_GC_EVERY)) -eq $((CONFLICT_GC_EVERY - 1)) ]; then cgc; fi
    if ccap; then cwrite false "mirror over $CONFLICT_MIRROR_MAX_MB MB"; return 0; fi
  fi
  if [ "$(jq length <<<"$todo")" -gt 0 ]; then
    cfetch "$todo" || { cwrite false "$CERR"; return 0; }
    rm -f "$CD/pairs.new"; : > "$CD/pairs.new"
    while read -r a b ah bh base; do
      if cpair "$a" "$b" "$ah" "$bh" "$base"; then nnew=$((nnew+1)); else echo "pr-watch: conflict check: pair $a-$b failed; retrying next pass" >&2; errs="$errs$a-$b
"; fi
    done < <(jq -r '.[]|"\(.a) \(.b) \(.aHead) \(.bHead) \(.base)"' <<<"$todo")
    wfile "$CD/pairs" "$(jq -nc --slurpfile n "$CD/pairs.new" --argjson o "$(cvalid)" '($n + $o) | unique_by([.a,.b]) | .[]')"
    CCHECKED=$((done_n + nnew)); CQUEUED=$((total - CCHECKED))
    wfile "$CD/queue" "$(printf '%s\n%s' "$rest" "$errs" | sed '/^$/d')"
    rm -f "$CD/pairs.new" "$CD/mt.out" "$CD/side.a" "$CD/side.b" "$CD/side.shared" "$CD/diff.a" "$CD/diff.b" "$CD/fetch.err"
  else
    wfile "$CD/pairs" "$(cvalid | jq -c '.[]')"
    wfile "$CD/queue" ""
  fi
  wfile "$CD/prs" "$(jq -r 'sort_by(.n)|.[]|"\(.n) \(.head) \(.base)"' <<<"$CPRS_ALL")"
  if [ -d "$STATE/overlap" ]; then
    exp=$(jq -r '.[]|select(.kind=="overlap")|"\(.a)-\(.b)-\(.aHead[0:7])-\(.bHead[0:7]).json"' < <(cvalid))
    while IFS= read -r r; do
      [ -n "$r" ] && { [ -n "$CONFLICT_OVERLAP" ] && printf '%s\n' "$exp" | grep -qxF -- "${r##*/}"; } || rm -f -- "$r"
    done < <(find "$STATE/overlap" -maxdepth 1 -type f -name '*.json')
  fi
  if [ -d "$M" ]; then csize; else CBYTES=""; fi
  cwrite true ""
  return 0
}
conflict_pass() { cpass_run; CPASS=$((CPASS+1)); return 0; }

pass_repo() { # one polling pass for a whole repo; returns 1 (having changed nothing) when any fetch fails
  local rc
  if [ -f "$STATE/since" ]; then repo_later; else repo_first; fi
  rc=$?
  if [ $rc -eq 0 ] && [ -n "$CONFLICT_CHECK" ]; then conflict_pass; fi
  return $rc
}

MENTIONS_JQ=$(cat <<'JQ'
def clean: gsub("[[:cntrl:]]";" ");
def isoz: type=="string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\\z");
($reasons|split(",")) as $R
| [.[]|select(type=="object")] as $items
| ($items|map(select(.updated_at|isoz)|.updated_at)|max) as $maxu
| {lines:($items|map(
    select((.subject|type=="object") and (.repository|type=="object") and (.reason|type=="string"))
    | .subject.type as $ty | .reason as $rs
    | select(($R|index($rs))!=null)
    | select($ty=="PullRequest" or $ty=="Issue")
    | select((.subject.url|type=="string") and (.subject.url|test("[[:cntrl:]]")|not))
    | (.subject.url|capture("^https://api\\.github\\.com/repos/(?<o>(?![^/]{40})[A-Za-z0-9][A-Za-z0-9-]*(?:_[A-Za-z0-9]+)?)/(?<n>(?!\\.{1,2}\\z)[A-Za-z0-9._-]{1,100})/(?<k>pulls|issues)/(?<num>[1-9][0-9]{0,6})\\z")?) as $u
    | select(($u.k=="pulls" and $ty=="PullRequest") or ($u.k=="issues" and $ty=="Issue"))
    | select((.repository.full_name|type=="string") and ((.repository.full_name|ascii_downcase)==(($u.o+"/"+$u.n)|ascii_downcase)))
    | select((.id|type=="string") and (.id|test("^[0-9]{1,20}\\z")))
    | select(.updated_at|isoz)
    | select(.updated_at>=$floor)
    | (.id+"."+(.updated_at|fromdateiso8601|tostring)) as $lid
    | select(($seen[0]|index($lid))==null)
    | ((.repository.owner|if type=="object" and (.login|type)=="string" then .login|ascii_downcase else "" end)) as $ol
    | (.repository.private==true or ($ol!="" and $ol==$me) or ($orgsok and $ol!="" and (($orgs[0]|index($ol))!=null))) as $tr
    | ((.subject.title // "")|if type=="string" then clean|.[0:200] else "" end) as $ti
    | {v:1,id:$lid,ts:.updated_at,reason:$rs,kind:(if $ty=="Issue" then "issue" else "pr" end),repo:($u.o+"/"+$u.n),number:($u.num|tonumber),trusted:$tr}+(if $ti!="" then {title:$ti} else {} end)
  )|unique_by(.id)|sort_by(.ts,.id)),maxu:$maxu}
JQ
)

mentions_date() { # the Date header of one notifications call as an ISO time (GitHub's clock, never the local one)
  gha -i "notifications?participating=true&per_page=1" 2>/dev/null | perl -e '%m=(Jan=>1,Feb=>2,Mar=>3,Apr=>4,May=>5,Jun=>6,Jul=>7,Aug=>8,Sep=>9,Oct=>10,Nov=>11,Dec=>12); while(<STDIN>){ if(/^Date:\s*\w+,\s*(\d+)\s+(\w+)\s+(\d+)\s+(\d+):(\d+):(\d+)/i && $m{$2}){ printf "%04d-%02d-%02dT%02d:%02d:%02dZ\n",$3,$m{$2},$1,$4,$5,$6; exit 0 } } exit 1'
}
pass_mentions() { # one pass over the account's notifications: record the direct mentions in mentions.jsonl; never mails, never writes to GitHub
  local since="" floor=$MENTIONS_SINCE q W l o now at orgsok=false out lines ids maxu tmp
  since=$(cat "$STATE/since" 2>/dev/null); [[ $since =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || since=""
  if [ -z "$since" ] && [ -z "$floor" ]; then # first pass: start from GitHub's clock, record nothing
    since=$(mentions_date) || { fail "gh api notifications (server time)"; return 1; }
    wfile "$STATE/since" "$since"; return 0
  fi
  if [ -z "$since" ] || { [ -n "$floor" ] && [[ $floor > $since ]]; }; then since=$floor; fi
  q=$(iso_add "$since" -60) || { fail "date arithmetic"; return 1; }
  now=$(date +%s); at=$(head -1 "$STATE/orgs" 2>/dev/null)
  if ! [[ $at =~ ^[0-9]+$ ]] || [ $((now - at)) -ge 3600 ]; then # a failed refresh keeps the old file; with none, only private repos are trusted
    if o=$(gha --paginate user/orgs --jq '.[].login' 2>/dev/null); then
      { printf '%s\n' "$now"; printf '%s\n' "$o" | tr 'A-Z' 'a-z' | grep -E '^[a-z0-9][a-z0-9-]*$' || true; } > "$STATE/orgs.tmp.$$" 2>/dev/null && mv "$STATE/orgs.tmp.$$" "$STATE/orgs" 2>/dev/null
      rm -f "$STATE/orgs.tmp.$$" 2>/dev/null
    fi
  fi
  at=$(head -1 "$STATE/orgs" 2>/dev/null); [[ $at =~ ^[0-9]+$ ]] && orgsok=true
  W=$(mktemp -d "$STATE/work.XXXXXX") || { fail "mktemp"; return 1; }
  l=$(gha --paginate "notifications?participating=true&all=true&since=$q&per_page=50" 2>"$W/err") || {
    grep -qE 'HTTP 40[34]' "$W/err" && echo "pr-watch: the token needs the notifications or repo scope" >&2
    cat "$W/err" >&2; rm -rf "$W"; fail "gh api notifications"; return 1; }
  jq -s 'add // []' <<<"$l" > "$W/l" 2>/dev/null && jq -e 'type=="array"' "$W/l" >/dev/null 2>&1 || { rm -rf "$W"; fail "jq (notifications)"; return 1; }
  jq -R -s 'split("\n")|map(select(length>0))' "$STATE/seen" > "$W/seen" 2>/dev/null || echo '[]' > "$W/seen"
  tail -n +2 "$STATE/orgs" 2>/dev/null | jq -R -s 'split("\n")|map(select(length>0))' > "$W/orgs" 2>/dev/null || echo '[]' > "$W/orgs"
  out=$(jq -c --slurpfile seen "$W/seen" --slurpfile orgs "$W/orgs" --argjson orgsok "$orgsok" --arg me "$LME" --arg reasons "$MENTIONS_REASONS" --arg floor "$floor" "$MENTIONS_JQ" "$W/l") || { rm -rf "$W"; fail "jq (notifications)"; return 1; }
  lines=$(jq -c '.lines[]' <<<"$out") || { rm -rf "$W"; fail "jq (notifications)"; return 1; }
  ids=$(jq -r '.lines[].id' <<<"$out") || { rm -rf "$W"; fail "jq (notifications)"; return 1; }
  maxu=$(jq -r '.maxu // empty' <<<"$out") || { rm -rf "$W"; fail "jq (notifications)"; return 1; }
  rm -rf "$W"
  [ -z "$lines" ] || printf '%s\n' "$lines" >> "$STATE/mentions.jsonl" || { fail "write mentions.jsonl"; return 1; }
  if [ -n "$ids" ]; then
    printf '%s\n' "$ids" >> "$STATE/seen"
    tmp="$STATE/seen.tmp.$$"; { tail -n 2000 "$STATE/seen" > "$tmp" && mv "$tmp" "$STATE/seen"; } 2>/dev/null || rm -f "$tmp"
  fi
  if [ -f "$STATE/mentions.jsonl" ] && [ "$(wc -l < "$STATE/mentions.jsonl")" -gt 1000 ]; then
    tmp="$STATE/mentions.tmp.$$"; { tail -n 500 "$STATE/mentions.jsonl" > "$tmp" && mv "$tmp" "$STATE/mentions.jsonl"; } 2>/dev/null || rm -f "$tmp"
  fi
  [ -n "$maxu" ] && [[ $maxu > $since ]] && since=$maxu
  wfile "$STATE/since" "$since"
  return 0
}

backoff_sleep() { # seconds to sleep: INTERVAL, or min(INTERVAL * 2^failures, 900) after failed passes with BACKOFF set
  if [ -n "$BACKOFF" ] && [ "$FAILS" -gt 0 ]; then awk -v i="$INTERVAL" -v n="$FAILS" 'BEGIN{s=i; for(k=0;k<n;k++){s*=2; if(s>=900){s=900;break}} if(s>900)s=900; printf "%s", s}'
  else printf '%s' "$INTERVAL"; fi
}

[ "$MODE" = repo ] && ITEM=$(jq -nc --arg t "$OR" --arg u "https://${HOSTN:-github.com}/$OR" '{title:$t,url:$u}')
[ "$MODE" = mentions ] && ITEM='{"title":"Mentions","url":"https://github.com/notifications"}'
while true; do
  ERR=""
  if [ "$MODE" = mentions ]; then pass_mentions; rc=$?; elif [ "$MODE" = issue ]; then pass_issue; rc=$?; elif [ "$MODE" = repo ]; then pass_repo; rc=$?; else pass; rc=$?; fi
  case $rc in 1) FAILS=$((FAILS+1));; *) FAILS=0;; esac
  if [ $rc -eq 1 ]; then write_status false; else write_status true; fi
  [ $rc -eq 2 ] && exit 0
  if [ -n "$ONCE" ]; then exit $rc; fi
  d=$(backoff_sleep); INTERVAL_SEC=$INTERVAL
  sleep "$d"
done
