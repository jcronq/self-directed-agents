#!/bin/bash
# Offline checks for the four adapted skills, the notice, the manual's skill index and the plan template.
# Contract: docs/superpowers-merge.md section 4.1. Run: bash tests/skills.test.sh (KIT=<dir> points it at another tree)
KIT="${KIT:-$(cd "$(dirname "$0")/.." && pwd)}"
P="$KIT/plugins/self-directed"; SK="$P/skills"; ORCH="$SK/orchestrate"; MAN="$ORCH/AGENTS.md"
DESIGN="$KIT/docs/superpowers-merge.md"; NOTICE="$P/THIRD_PARTY_NOTICES.md"
NEW="brainstorm write-plan debug test-first"
fails=0; passes=0

desc_of() { case $1 in
  brainstorm) echo "Use when asked to add a feature, build something, or make a change whose shape is vague (add a feature, build something, make it better) and what the owner wants is unclear. Not for small clear asks (a typo, a one-file fix, a config tweak) or details the lead can decide.";;
  write-plan) echo "Use when work spans several files, steps or packages, before building, so a plan exists first. Not for a single small change.";;
  debug) echo "Use when a test fails or is flaky, something crashes, a bug is intermittent, or a result is wrong and the cause is not proven. Not needed for an obvious one-line fix with a clear error.";;
  test-first) echo "Use when implementing a feature or fixing a bug in a repo that has tests, before writing the code. Not for throwaway spikes or prototypes, or for small asks.";; esac; }
level_of() { case $1 in brainstorm|write-plan) echo prototype;; debug) echo any;; test-first) echo solid;; esac; }
source_of() { case $1 in brainstorm) echo brainstorming;; write-plan) echo writing-plans;; debug) echo systematic-debugging;; test-first) echo test-driven-development;; esac; }
refs_of() { case $1 in write-plan) echo plan-template.md;; debug) echo "root-cause-tracing.md defense-in-depth.md condition-based-waiting.md";; test-first) echo testing-anti-patterns.md;; esac; }
credit_of() { echo "Adapted from Superpowers v7.0.2 (commit 22f0b46), skill \"$(source_of "$1")\", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md."; }

# check NAME CMD...: the command asserts and prints its reason on stdout; nonzero is a failure
check() { local name=$1 out; shift; out=$("$@" 2>&1); if [ $? -eq 0 ]; then echo "PASS $name"; passes=$((passes+1)); else echo "FAIL $name"; [ -n "$out" ] && echo "$out" | sed 's/^/     /'; fails=$((fails+1)); fi; }
need() { [ -f "$1" ] || { echo "missing file: ${1#$KIT/}"; return 1; }; }
fm_get() { awk -v k="$2" 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1&&index($0,k": ")==1{print substr($0,length(k)+3);exit}' "$1"; }
eq() { [ "$1" = "$2" ] || { echo "expected: $2"; echo "actual:   $1"; return 1; }; }
skill_dirs() { local d; for d in "$SK"/*/; do [ -f "${d}SKILL.md" ] && basename "$d"; done; }

c_name() { need "$SK/$1/SKILL.md" && eq "$(fm_get "$SK/$1/SKILL.md" name)" "$1"; }
c_desc() { need "$SK/$1/SKILL.md" && eq "$(fm_get "$SK/$1/SKILL.md" description)" "$(desc_of "$1")"; }
c_desc_levels() { need "$SK/$1/SKILL.md" || return 1; local d; d=$(fm_get "$SK/$1/SKILL.md" description); [ -n "$d" ] || { echo "no description"; return 1; }
  ! echo "$d" | grep -qE '\b(Spike|Prototype|Solid|Autonomous)\b' || { echo "description names an effort level: $d"; return 1; }; }
c_credit() { need "$SK/$1/SKILL.md" || return 1; grep -qxF "$(credit_of "$1")" "$SK/$1/SKILL.md" || { echo "credit line not found: $(credit_of "$1")"; return 1; }; }
c_credit_pos() { need "$SK/$1/SKILL.md" || return 1; local l; l=$(awk 'f&&NF{print;exit} /^# /&&!f{f=1}' "$SK/$1/SKILL.md"); eq "$l" "$(credit_of "$1")"; }
c_length() { need "$SK/$1/SKILL.md" || return 1; local n; n=$(wc -l < "$SK/$1/SKILL.md" | tr -d ' '); [ "$n" -le 200 ] || { echo "$n lines, limit 200"; return 1; }; }
c_refs() { need "$SK/$1/SKILL.md" || return 1; local r bad=0; for r in $(refs_of "$1"); do [ -f "$SK/$1/$r" ] || { echo "missing reference file: skills/$1/$r"; bad=1; }; done; return $bad; }
c_skill_set() { eq "$(skill_dirs | sort | tr '\n' ' ')" "brainstorm debug orchestrate project-profile tech-writing test-first write-plan "; }

TW_DESC="Use when writing or revising any document longer than a short chat reply: design doc, README, guide, API doc, report, review finding, commit message, PR description, error message. Not needed for a one-line answer."
c_tw_name() { need "$SK/tech-writing/SKILL.md" && eq "$(fm_get "$SK/tech-writing/SKILL.md" name)" tech-writing; }
c_tw_desc() { need "$SK/tech-writing/SKILL.md" && eq "$(fm_get "$SK/tech-writing/SKILL.md" description)" "$TW_DESC" && { ! echo "$TW_DESC" | grep -qE '\b(Spike|Prototype|Solid|Autonomous)\b' || { echo "description names an effort level"; return 1; }; }; }
c_tw_credit() { need "$SK/tech-writing/SKILL.md" || return 1; local u bad=0; for u in https://developers.google.com/tech-writing/one https://developers.google.com/tech-writing/two https://developers.google.com/tech-writing/error-messages; do grep -qF "$u" "$SK/tech-writing/SKILL.md" || { echo "no credit URL: $u"; bad=1; }; done; grep -qF "Google owns the originals" "$SK/tech-writing/SKILL.md" || { echo "no attribution line"; bad=1; }; return $bad; }
c_tw_length() { local f n bad=0; for f in "$SK"/tech-writing/*.md; do n=$(wc -l < "$f" | tr -d ' '); [ "$n" -le 200 ] || { echo "${f#$KIT/}: $n lines, limit 200"; bad=1; }; done; need "$SK/tech-writing/error-messages.md" || bad=1; return $bad; }
c_tw_paths() { need "$SK/tech-writing/SKILL.md" || return 1; local f p bad=0; for f in "$SK"/tech-writing/*.md; do for p in $(grep -oE '\]\([^)]*\)' "$f" | sed -e 's/^](//' -e 's/)$//' | grep -vE '://|^$'); do [ -e "$SK/tech-writing/$p" ] || { echo "${f#$KIT/}: $p does not resolve"; bad=1; }; done; done; return $bad; }
c_tw_wired() { local bad=0; grep -qF 'tech-writing' "$ORCH/prompts/docs-reviewer.md" || { echo "docs-reviewer.md does not name tech-writing"; bad=1; }
  grep -qF 'tech-writing' "$ORCH/prompts/worker.md" || { echo "worker.md does not name tech-writing"; bad=1; }
  grep -q '^## 12\. Writing' "$MAN" || { echo "manual has no section 12 Writing"; bad=1; }
  grep -qF 'tech-writing' "$KIT/README.md" || { echo "README does not name tech-writing"; bad=1; }; return $bad; }

c_notice() { need "$NOTICE" || return 1; local bad=0 s
  for s in "Permission is hereby granted, free of charge" "THE SOFTWARE IS PROVIDED \"AS IS\"" "Copyright (c) 2025 Jesse Vincent" "22f0b46" "v7.0.2"; do
    grep -qF "$s" "$NOTICE" || { echo "notice lacks: $s"; bad=1; }; done; return $bad; }
c_notice_link() { [ -L "$KIT/THIRD_PARTY_NOTICES.md" ] || { echo "root THIRD_PARTY_NOTICES.md is not a symlink"; return 1; }
  eq "$(readlink "$KIT/THIRD_PARTY_NOTICES.md")" "plugins/self-directed/THIRD_PARTY_NOTICES.md" && [ -f "$KIT/THIRD_PARTY_NOTICES.md" ] || { echo "symlink does not resolve to a file"; return 1; }; }

c_residue() { local d; for d in $NEW; do need "$SK/$d/SKILL.md" || return 1; done
  local hits; hits=$(cd "$KIT" && grep -rnIE 'superpowers:|human partner|EXTREMELY|SUBAGENT-STOP|docs/superpowers/' plugins README.md install.sh --exclude=THIRD_PARTY_NOTICES.md | grep -v THIRD_PARTY_NOTICES)
  [ -z "$hits" ] || { echo "$hits"; return 1; }; }
c_noscripts() { local d bad=0 f; for d in $NEW; do [ -d "$SK/$d" ] || { echo "missing directory: skills/$d"; return 1; }
  f=$(find "$SK/$d" \( -type f ! -name '*.md' \) -o \( -type f -perm -u+x \) -o -iname '*hook*' -o -type l); [ -z "$f" ] || { echo "$f"; bad=1; }; done; return $bad; }

# paths a skill file mentions: ../ paths, markdown link targets, and bare names of the contract's sibling files
paths_in() { local f=$1
  grep -oE '\.\./[A-Za-z0-9_./-]*[A-Za-z0-9_/-]' "$f"
  grep -oE '\]\([^)]*\)' "$f" | sed -e 's/^](//' -e 's/)$//' -e 's/#.*//' | grep -vE '^$|://|^mailto:'
  grep -oE '`[A-Za-z0-9_-]+\.md`' "$f" | tr -d '`' | grep -xE 'SKILL\.md|plan-template\.md|root-cause-tracing\.md|defense-in-depth\.md|condition-based-waiting\.md|testing-anti-patterns\.md'; }
c_paths_skill() { need "$SK/$1/SKILL.md" || return 1; local f d=$SK/$1 p bad=0
  for f in "$d"/*.md; do for p in $(paths_in "$f" | sort -u); do [ -e "$(dirname "$f")/$p" ] || { echo "${f#$KIT/}: $p does not resolve"; bad=1; }; done; done; return $bad; }
INDEX_RE='^(\.\./[a-z-]+/SKILL\.md|SKILL\.md)$'
index_section() { awk '/^## 1b\./{f=1;next} f&&/^## /{exit} f' "$MAN"; }
index_rows() { index_section | awk -F'|' 'NF>=6&&$5~/SKILL\.md/{for(i=2;i<=5;i++){gsub(/`/,"",$i);gsub(/^ +| +$/,"",$i)} print $3 "\t" $4 "\t" $5}'; }
c_index_exists() { index_section | grep -q . || { echo "no section '## 1b.' in the manual"; return 1; }
  local a b c; a=$(grep -n '^## 1a\.' "$MAN" | cut -d: -f1); b=$(grep -n '^## 1b\.' "$MAN" | cut -d: -f1); c=$(grep -n '^## 2\.' "$MAN" | head -1 | cut -d: -f1)
  [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ] || { echo "1b is not between 1a and 2 (1a:$a 1b:$b 2:$c)"; return 1; }; }
c_index_set() { index_section | grep -q . || { echo "no section '## 1b.'"; return 1; }
  eq "$(index_rows | cut -f1 | sort | tr '\n' ' ')" "$(skill_dirs | sort | tr '\n' ' ')"; }
c_index_paths() { local n=0 bad=0 s l p; while IFS="$(printf '\t')" read -r s l p; do [ -n "$s" ] || continue; n=$((n+1))
    echo "$p" | grep -qE "$INDEX_RE" || { echo "$s: path '$p' does not match the pattern"; bad=1; continue; }
    [ -f "$ORCH/$p" ] || { echo "$s: $p does not resolve from the manual's directory"; bad=1; }
    if [ "$s" = orchestrate ]; then eq "$p" "SKILL.md" || bad=1; else eq "$p" "../$s/SKILL.md" || bad=1; fi; done <<EOF
$(index_rows)
EOF
  [ $n -gt 0 ] || { echo "index has no rows"; return 1; }; return $bad; }
# the effort table's header names the levels; a row's first column that is not 'None' is the minimum level for that stage
table_row() { awk -F'|' -v k="$1" '/^## 1a\./{f=1;next} f&&/^## /{exit} f&&$2~"^ *"k" *$"{for(i=3;i<=6;i++){gsub(/^ +| +$/,"",$i);print $i};exit}' "$MAN"; }
c_effort_table() { eq "$(awk -F'|' '/^## 1a\./{f=1;next} f&&/^## /{exit} f&&$3~/Spike/{for(i=3;i<=6;i++){gsub(/ /,"",$i);printf "%s ",$i};exit}' "$MAN")" "Spike Prototype Solid Autonomous "; }
c_index_levels() { local s l p bad=0 want n=0; while IFS="$(printf '\t')" read -r s l p; do [ -n "$s" ] || continue; n=$((n+1)); l=$(echo "$l" | tr 'A-Z' 'a-z')
    case $l in spike|prototype|solid|autonomous|any) ;; *) echo "$s: level '$l' is not a level name or 'any'"; bad=1;; esac
    case $s in brainstorm|write-plan|debug|test-first) want=$(level_of "$s"); eq "$l" "$want" >/dev/null || { echo "$s: level '$l', contract says $want"; bad=1; };; esac; done <<EOF
$(index_rows)
EOF
  [ $n -gt 0 ] || { echo "index has no rows"; return 1; }; return $bad; }
first_level_where() { local i=0 lv c; for lv in spike prototype solid autonomous; do i=$((i+1)); c=$(table_row "$1" | sed -n "${i}p"); echo "$c" | grep -qiE "$2" && ! echo "$c" | grep -qiE "$3" && { echo $lv; return; }; done; echo none; }
c_levels_vs_1a() { local tf dp; tf=$(first_level_where Tests 'test-first' '^$'); dp=$(first_level_where "Design stage" '.' '^none$')
  eq "$tf" solid >/dev/null || { echo "section 1a: first test-first level is '$tf', expected solid"; return 1; }
  eq "$dp" prototype >/dev/null || { echo "section 1a: first design level is '$dp', expected prototype"; return 1; }
  [ "$(index_rows | awk -F'\t' '$1=="test-first"{print tolower($2)}')" = "$tf" ] || { echo "index level of test-first differs from section 1a ($tf)"; return 1; }
  [ "$(index_rows | awk -F'\t' '$1=="brainstorm"{print tolower($2)}')" = "$dp" ] || { echo "index level of brainstorm differs from section 1a ($dp)"; return 1; }
  [ "$(index_rows | awk -F'\t' '$1=="write-plan"{print tolower($2)}')" = "$dp" ] || { echo "index level of write-plan differs from section 1a ($dp)"; return 1; }; }

PLAN_FIELDS="effort level|package|owned files|consumes|provides|dependencies|waves|critical path|leftover id|acceptance criteria|live test"
norm() { tr 'A-Z_-' 'a-z  '; }
c_plan_fields() { need "$SK/write-plan/plan-template.md" || return 1; local t f bad=0; t=$(norm < "$SK/write-plan/plan-template.md")
  local IFS='|'; for f in $PLAN_FIELDS; do echo "$t" | grep -qF "$f" || { echo "plan-template.md lacks field: $f"; bad=1; }; done; return $bad; }
c_plan_source() { local sec f bad=0; sec=$(awk '/^## 1\. Plan/{f=1;next} f&&/^## /{exit} f' "$ORCH/SKILL.md" | norm)
  [ -n "$sec" ] || { echo "no '## 1. Plan' section in orchestrate/SKILL.md"; return 1; }
  echo "$sec" | grep -qF 'write plan/plan template.md' && return 0
  local IFS='|'; for f in "effort level" "package list" "owned files" consumes provides dependencies waves "critical path"; do echo "$sec" | grep -qF "$f" || { echo "Plan section neither lists '$f' nor points to write-plan/plan-template.md"; bad=1; }; done; return $bad; }

c_credit_lines() { local f bad=0 n l p; for f in "$MAN" "$ORCH/prompts/_common.md" "$ORCH/prompts/revise.md" "$ORCH/prompts/reviewer.md" "$ORCH/SKILL.md" "$KIT/README.md"; do
    need "$f" || { bad=1; continue; }
    l=$(grep -E 'THIRD_PARTY_NOTICES\.md' "$f"); [ -n "$l" ] || { echo "${f#$KIT/}: no credit line naming THIRD_PARTY_NOTICES.md"; bad=1; continue; }
    for p in $(echo "$l" | grep -oE '[A-Za-z0-9_./-]*THIRD_PARTY_NOTICES\.md' | sort -u); do [ -e "$(dirname "$f")/$p" ] || { echo "${f#$KIT/}: $p does not resolve"; bad=1; }; done; done
  for f in $NEW; do grep -q 'THIRD_PARTY_NOTICES\.md' "$SK/$f/SKILL.md" 2>/dev/null || { echo "skills/$f/SKILL.md: no credit line"; bad=1; }; done
  for f in $NEW; do [ -f "$SK/$f/SKILL.md" ] && ! [ -e "$SK/$f/../../THIRD_PARTY_NOTICES.md" ] && { echo "skills/$f: ../../THIRD_PARTY_NOTICES.md does not resolve"; bad=1; }; done; return $bad; }

c_heavy() { need "$DESIGN" || return 1; grep -qE 'heavy' "$DESIGN" && grep -qiE 'at most two' "$DESIGN" && grep -qE 'through `heavy`|via `heavy`|`heavy <command>`|run through .heavy' "$DESIGN" || { echo "design does not state that heavy jobs go through 'heavy', at most two at once"; return 1; }
  grep -iE 'at most two' "$DESIGN" | grep -qiE 'heavy' || { echo "no line ties 'at most two' to heavy jobs"; return 1; }; }
c_bash_n() { local f bad=0; for f in "$KIT/install.sh" "$KIT"/tests/*.sh "$ORCH"/scripts/*.sh; do bash -n "$f" 2>&1 || { echo "bash -n failed: ${f#$KIT/}"; bad=1; }; done; return $bad; }

for s in $NEW; do
  check "$s: SKILL.md name equals directory" c_name $s
  check "$s: description is the exact contract string" c_desc $s
  check "$s: description names no effort level" c_desc_levels $s
  check "$s: credit line present, exact" c_credit $s
  check "$s: credit line directly under the title" c_credit_pos $s
  check "$s: SKILL.md at most 200 lines" c_length $s
  check "$s: reference files exist" c_refs $s
  check "$s: every relative path resolves" c_paths_skill $s
done
check "tech-writing: name equals directory" c_tw_name
check "tech-writing: description is the exact string, names no effort level" c_tw_desc
check "tech-writing: Google attribution line and course URLs" c_tw_credit
check "tech-writing: every file at most 200 lines, error-messages.md exists" c_tw_length
check "tech-writing: relative links resolve" c_tw_paths
check "tech-writing: wired into the manual, docs-reviewer, worker and README" c_tw_wired
check "skill directories are exactly the seven" c_skill_set
check "THIRD_PARTY_NOTICES.md holds the MIT text, Jesse Vincent, v7.0.2, 22f0b46" c_notice
check "root THIRD_PARTY_NOTICES.md is a symlink that resolves" c_notice_link
check "no superpowers: residue (credit lines aside), human partner, EXTREMELY, SUBAGENT-STOP, docs/superpowers/" c_residue
check "no scripts, hooks or non-markdown files in the new skill directories" c_noscripts
check "credit lines in the manual, prompts, orchestrate skill and README resolve" c_credit_lines
check "manual has section 1b between 1a and 2" c_index_exists
check "index lists exactly the skill directories" c_index_set
check "index paths match the pattern and resolve from the manual's directory" c_index_paths
check "section 1a table names the four levels" c_effort_table
check "index levels match the contract" c_index_levels
check "index levels agree with the section 1a table" c_levels_vs_1a
check "plan-template.md has every Plan field" c_plan_fields
check "orchestrate Plan section lists the fields or points to the template" c_plan_source
check "design states that heavy jobs go through heavy, at most two" c_heavy
check "bash -n passes on install.sh and every script" c_bash_n

echo "$passes passed, $fails failed"
[ $fails -eq 0 ] && echo "all passed"
exit $((fails > 0))
