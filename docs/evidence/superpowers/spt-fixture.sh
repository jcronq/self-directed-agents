#!/bin/bash
# usage: spt-fixture.sh DEST  -- builds a good tree from the worktree plus fake skills
HERE=$(cd "$(dirname "$0")" && pwd); SRC=${SRC:-$(cd "$HERE/../../.." && pwd)}; D=$1
rm -rf "$D"; mkdir -p "$D"; (cd "$SRC" && tar --exclude=.git -cf - .) | (cd "$D" && tar xf -)
P=$D/plugins/self-directed; SK=$P/skills
. <(sed -n '/^desc_of()/,/^credit_of()/p' "$SRC/tests/skills.test.sh")
for s in brainstorm write-plan debug test-first; do mkdir -p "$SK/$s"
  printf -- '---\nname: %s\ndescription: %s\n---\n\n# %s\n\n%s\n\nSee `../orchestrate/SKILL.md`.\n' "$s" "$(desc_of $s)" "$s" "$(credit_of $s)" > "$SK/$s/SKILL.md"
  for r in $(refs_of $s); do echo "# ref" > "$SK/$s/$r"; done; done
echo "# plan: Effort level, Package list, owned_files, consumes, provides, Dependencies, Waves, Critical path, Leftover id ranges, Acceptance criteria, Live test plan" > "$SK/write-plan/plan-template.md"
printf 'Permission is hereby granted, free of charge\nTHE SOFTWARE IS PROVIDED "AS IS"\nCopyright (c) 2025 Jesse Vincent\nSuperpowers v7.0.2 commit 22f0b46\n' > "$P/THIRD_PARTY_NOTICES.md"
ln -sfn plugins/self-directed/THIRD_PARTY_NOTICES.md "$D/THIRD_PARTY_NOTICES.md"
O=$SK/orchestrate
echo 'Credits: see [notice](../../THIRD_PARTY_NOTICES.md).' >> "$O/AGENTS.md"
for f in prompts/_common.md prompts/revise.md prompts/reviewer.md; do echo 'Credit: Superpowers, see ../../../THIRD_PARTY_NOTICES.md.' >> "$O/$f"; done
echo 'Credit: Superpowers, see ../../THIRD_PARTY_NOTICES.md.' >> "$O/SKILL.md"
echo 'Credits: Superpowers, see plugins/self-directed/THIRD_PARTY_NOTICES.md.' >> "$D/README.md"
if ! grep -q "^## 1b\." "$O/AGENTS.md"; then awk '/^## 2\. /&&!d{print "## 1b. Skills: when to reach for one\n\n| Situation | Skill | Minimum level | Path |\n|---|---|---|---|\n| big ask | `brainstorm` | Prototype | `../brainstorm/SKILL.md` |\n| plan | `write-plan` | Prototype | `../write-plan/SKILL.md` |\n| bug | `debug` | any | `../debug/SKILL.md` |\n| tests | `test-first` | Solid | `../test-first/SKILL.md` |\n| deliver | `orchestrate` | Prototype | `SKILL.md` |\n| profile | `project-profile` | any | `../project-profile/SKILL.md` |\n";d=1}1' "$O/AGENTS.md" > "$O/AGENTS.md.n" && mv "$O/AGENTS.md.n" "$O/AGENTS.md"; fi
