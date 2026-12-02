#!/bin/bash
# Builds the local "GitHub" for the conflict-check tests: a bare origin with refs/pull/<n>/head refs and open-pulls.json for the stub gh.
# Source it, then: pf_init DIR; pf_branch DIR name; pf_pr DIR N BASE FILE LINE TEXT [LOGIN] [draft]; pf_push DIR N FILE LINE TEXT; pf_big DIR N BASE MB;
# pf_many DIR COUNT BASE; pf_close DIR N; pf_login DIR N LOGIN; pf_hostile_base DIR
# The base branch is main: f.txt has ten lines (l1..l10), g.txt and h.txt one line each. Needs git; real git config is ignored.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
pf_w() { git -C "$1/work" "${@:2}"; }
pf_init() { # DIR
  rm -rf "$1"; mkdir -p "$1"; git init -q --bare "$1/origin.git"; git init -q "$1/work"
  pf_w "$1" checkout -q -b main
  seq 1 10 | sed 's/^/l/' > "$1/work/f.txt"; echo g > "$1/work/g.txt"; echo h > "$1/work/h.txt"
  pf_w "$1" add -A; pf_w "$1" commit -q -m base; pf_w "$1" push -q "$1/origin.git" main
  echo '[]' > "$1/open-pulls.json"; echo 0 > "$1/clock"
}
pf_branch() { git -C "$1/origin.git" update-ref "refs/heads/$2" "$(git -C "$1/origin.git" rev-parse refs/heads/main)"; }
pf_entry() { # DIR N BASE LOGIN DRAFT: add or replace the open-pulls.json entry for PR N at its current ref
  local sha t; sha=$(git -C "$1/origin.git" rev-parse "refs/pull/$2/head"); t=$(( $(cat "$1/clock") + 1 )); echo $t > "$1/clock"
  jq --argjson n "$2" --arg sha "$sha" --arg base "$3" --arg login "$4" --argjson draft "$5" --arg up "$(printf '2026-02-01T10:%02d:00Z' "$t")" \
    'map(select(.number!=$n)) + [{number:$n,title:("PR "+($n|tostring)),body:("body of "+($n|tostring)),state:"open",draft:$draft,updated_at:$up,user:{login:$login},head:{sha:$sha},base:{ref:$base}}]' \
    "$1/open-pulls.json" > "$1/open-pulls.tmp" && mv "$1/open-pulls.tmp" "$1/open-pulls.json"
}
pf_commit() { # DIR N BASE: commit what is staged in work on top of BASE and publish it as the head of PR N
  pf_w "$1" commit -q -m "pr $2"; git -C "$1/work" push -q -f "$1/origin.git" "HEAD:refs/pull/$2/head"
}
pf_edit() { # DIR FILE LINE TEXT: replace line LINE of FILE (create the file when LINE is 0)
  if [ "$3" = 0 ]; then printf '%s\n' "$4" > "$1/work/$2"; else sed -i.bak "${3}s/.*/$4/" "$1/work/$2"; rm -f "$1/work/$2.bak"; fi
  pf_w "$1" add -A
}
pf_pr() { # DIR N BASE FILE LINE TEXT [LOGIN] [draft]
  pf_w "$1" fetch -q "$1/origin.git" "+refs/heads/$3:refs/remotes/o/$3"; pf_w "$1" checkout -q --detach "refs/remotes/o/$3"
  pf_edit "$1" "$4" "$5" "$6"; pf_commit "$1" "$2" "$3"; pf_entry "$1" "$2" "$3" "${7:-dev}" "$([ "${8:-}" = draft ] && echo true || echo false)"
}
pf_push() { # DIR N FILE LINE TEXT: a new commit on top of PR N's head (a push to its branch)
  pf_w "$1" fetch -q "$1/origin.git" "+refs/pull/$2/head:refs/remotes/o/pr$2"; pf_w "$1" checkout -q --detach "refs/remotes/o/pr$2"
  pf_edit "$1" "$3" "$4" "$5"; pf_commit "$1" "$2" x
  jq --argjson n "$2" --arg sha "$(git -C "$1/origin.git" rev-parse "refs/pull/$2/head")" 'map(if .number==$n then .head.sha=$sha else . end)' "$1/open-pulls.json" > "$1/open-pulls.tmp" && mv "$1/open-pulls.tmp" "$1/open-pulls.json"
}
pf_big() { # DIR N BASE MB: a PR adding an incompressible file of MB megabytes
  pf_w "$1" fetch -q "$1/origin.git" "+refs/heads/$3:refs/remotes/o/$3"; pf_w "$1" checkout -q --detach "refs/remotes/o/$3"
  head -c $(($4 * 1048576)) /dev/urandom > "$1/work/big$2.bin"; pf_w "$1" add -A; pf_commit "$1" "$2" "$3"; pf_entry "$1" "$2" "$3" dev false
}
pf_close() { jq --argjson n "$2" 'map(select(.number!=$n))' "$1/open-pulls.json" > "$1/open-pulls.tmp" && mv "$1/open-pulls.tmp" "$1/open-pulls.json"; }
pf_hostile_base() { # DIR: add files with hostile names to main (ten lines each): a leading dash, "..", a newline, a control character
  local n
  for n in "-d.txt" "a..b.txt" "nl
x.txt" "ctl$(printf '\001').txt"; do seq 1 10 | sed 's/^/l/' > "$1/work/$n"; done
  pf_w "$1" checkout -q main; pf_w "$1" add -A; pf_w "$1" commit -q -m hostile; pf_w "$1" push -q "$1/origin.git" main
}
pf_many() { # DIR COUNT BASE: COUNT PRs on BASE, each adding its own file p<i>.txt (all merge cleanly), built in the bare origin without a work tree
  local i tree blob c sha o="$1/origin.git" ix="$1/many.idx"
  for i in $(seq 1 "$2"); do
    blob=$(echo "p$i" | git -C "$o" hash-object -w --stdin)
    GIT_INDEX_FILE=$ix git -C "$o" read-tree "refs/heads/$3"; GIT_INDEX_FILE=$ix git -C "$o" update-index --add --cacheinfo 100644 "$blob" "p$i.txt"
    tree=$(GIT_INDEX_FILE=$ix git -C "$o" write-tree); c=$(git -C "$o" commit-tree "$tree" -p "refs/heads/$3" -m "pr $i")
    git -C "$o" update-ref "refs/pull/$i/head" "$c"; pf_entry "$1" "$i" "$3" dev false
  done
  rm -f "$ix"
}
pf_login() { jq --argjson n "$2" --arg l "$3" 'map(if .number==$n then .user.login=$l else . end)' "$1/open-pulls.json" > "$1/open-pulls.tmp" && mv "$1/open-pulls.tmp" "$1/open-pulls.json"; }
