# Superpowers evidence: skills test mutation harness

`spt-fixture.sh DEST` builds a known-good tree in DEST from this repo plus stand-in skills. `spt-mutate.sh` rebuilds it, applies one deliberate break at a time and shows which `tests/skills.test.sh` checks fail and how many. It exits non-zero if any mutation fails no check (the one control, marked "must stay green", must fail none). Run `bash docs/evidence/superpowers/spt-mutate.sh` from the repo root. Set `SRC` to use another checkout and `MUT_DIR` for the scratch tree. It uses BSD `sed -i ''` (macOS).
