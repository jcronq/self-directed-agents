# Plan: add `add` and `list` notes commands to notes-cli

## Effort level
Solid (set by the owner).

## Goal and spec
Goal: `add TEXT` appends a note and `list` prints all notes, without breaking the greeting.
Spec: the owner's brainstorm answers (2026-11-30), restated here word for word:
- stored in a plain JSON file `notes.json` in the current directory
- newest last
- no edit/delete/tags
- keep the existing greeting behaviour working
Project constraints (PROJECT_PROFILE.md): stdlib only; `main(argv=None)` is the single entry point.

## File map
| File | Responsibility | Package |
|---|---|---|
| `notes_cli/notes.py` (new) | read/append `notes.json`; no argparse, no printing | A |
| `tests/test_notes.py` (new) | unit tests for `notes.py` | A |
| `notes_cli/cli.py` | command dispatch: `add` / `list` / greeting | B |
| `tests/test_cli.py` | CLI tests through `main(argv)` (existing tests stay unchanged) | B |
| `README.md` | usage for greeting + notes; known limitations | B |
| `PROJECT_PROFILE.md`, this plan | lead | lead |

## Packages

### A: storage
- **brief:** implement `notes_cli/notes.py` using only stdlib (`json`, `os`, `pathlib`, `tempfile`).
- **owned_files:** `notes_cli/notes.py`, `tests/test_notes.py`
- **provides:**
  - `NOTES_FILENAME = "notes.json"`
  - `class NotesFileError(Exception)`: raised with a message naming the path when the file is not valid UTF-8 JSON (including a 0-byte file) or not a JSON array of strings. `UnicodeDecodeError` is wrapped; other `OSError`s propagate unchanged.
  - `load_notes(path: pathlib.Path) -> list[str]`: returns `[]` if the file is missing, the list otherwise (in file order).
  - `add_note(path: pathlib.Path, text: str) -> int`: loads, appends `text` at the end, writes it back, and returns the new note count. `text` is stored exactly as given (not stripped). Raises `ValueError` if `text.strip() == ""`. Raises `NotesFileError` and **leaves the file byte-for-byte unchanged** if the existing file is invalid.
  - File format: a UTF-8 JSON array of strings, written with `ensure_ascii=False, indent=2` and a trailing newline. The write goes to a temp file in the same directory and then `os.replace`, so a crash mid-write never truncates notes.json, and no temp file is left behind on success or failure.
- **acceptance tests** (all use `tmp_path`):
  - `test_load_missing_returns_empty`: `load_notes(tmp_path/"notes.json") == []`
  - `test_add_then_load_newest_last`: add "first" returns 1, add "second" returns 2 → `["first", "second"]`
  - `test_file_is_plain_json_array`: after adding "a", `json.loads(file.read_text("utf-8")) == ["a"]`; the only file in `tmp_path` is `notes.json`
  - `test_unicode_roundtrip`: "café ✓" comes back intact and appears literally (not `\u` escaped) in the file text
  - `test_add_blank_raises`: `add_note(p, "   ")` raises ValueError; the file still does not exist
  - `test_corrupt_file_raises_and_is_untouched`: file `"{not json"` → `add_note` raises NotesFileError; bytes unchanged; `load_notes` raises too
  - `test_non_list_json_raises`: file `{"a": 1}` → NotesFileError; file `[1]` → NotesFileError
  - `test_non_utf8_raises`: file bytes `b"\xff\xfe[]"` → `load_notes` raises NotesFileError
  - `test_text_stored_as_given`: `add_note(p, "  milk ")` → `load_notes(p) == ["  milk "]`
- **check:** `python3 -m pytest -q tests/test_notes.py` → `9 passed`
- **dependencies:** none. **Leftovers:** L1–L9.

### B: CLI wiring + docs
- **brief:** in `main(argv=None)`: if `argv` (default `sys.argv[1:]`) starts with `add` or `list`, parse with a notes parser (prog `notes`); otherwise run the existing greeting parser unchanged. `main` returns an int exit code; `if __name__ == "__main__": sys.exit(main())`.
  - `add TEXT...`: `nargs="+"`, joined with a single space (`add buy milk` == `add "buy milk"`). The notes file is `Path.cwd() / NOTES_FILENAME`, resolved at call time. Prints `Added note N.` (N = the `add_note` return value) to stdout, returns 0.
  - `list`: prints each note on its own line as `N. text` (1-based, newest last), returns 0. With no notes: prints nothing to stdout, prints `No notes yet.` to stderr, returns 0.
  - Errors: `ValueError` (blank text), `NotesFileError` or `OSError` → message on stderr prefixed `notes: error: `, return 1, no traceback.
  - README: the greeting usage (unchanged), `python -m notes_cli.cli add TEXT`, `python -m notes_cli.cli list`, where notes are stored, how to add a note starting with `-` (`add -- -5 degrees`), and a "Known limitations" list citing L1, L2 and L10 below. Fix "writen" → "written".
- **owned_files:** `notes_cli/cli.py`, `tests/test_cli.py`, `README.md`
- **consumes:** A's `NOTES_FILENAME`, `NotesFileError`, `load_notes`, `add_note`, exactly as above.
- **acceptance tests** (in `tests/test_cli.py`; use `monkeypatch.chdir(tmp_path)` and `capsys`):
  - `test_greeting_stdout_unchanged`: `main(["Ann"])` prints `Hello, Ann!\n`, returns 0
  - `test_greeting_out_file_unchanged`: `main(["Ann", "--out", "h.txt"])` writes `Hello, Ann!\n`
  - `test_add_and_list_newest_last`: `main(["add","first"])`, `main(["add","buy","milk"])` → `main(["list"])` prints `1. first\n2. buy milk\n`
  - `test_add_reports_count`: the second add prints `Added note 2.`
  - `test_add_writes_notes_json_in_cwd`: `tmp_path/"notes.json"` exists and parses to the list
  - `test_list_empty`: stdout `""`, stderr contains `No notes yet.`, returns 0
  - `test_add_blank_errors`: `main(["add", " "])` returns 1, stderr starts with `notes: error:`
  - `test_corrupt_file_errors_cleanly`: `notes.json` = `"{bad"` → both `add x` and `list` return 1 with `notes: error:`; file unchanged
  - `test_add_without_text_is_usage_error`: `main(["add"])` raises `SystemExit` with code 2
  - `test_add_dash_note_after_double_dash`: `main(["add","--","-5 degrees"])` returns 0; list prints `1. -5 degrees\n`
  - `test_notes_path_is_directory_errors_cleanly`: `notes.json` is a directory → `main(["list"])` returns 1, stderr starts with `notes: error:`
- **check:** `python3 -m pytest -q tests/test_cli.py` → `14 passed` (3 existing + 11 new)
- **dependencies:** A's interface (fixed in this plan), so B launches at the same time as A; once A lands, B rebases on it. **Leftovers:** L10–L19.

## Waves
| Wave | Packages | Starts when |
|---|---|---|
| 1 | A, B | now (the interface is fixed above) |
| merge | integrator (lead) | A and B pass first-pass review |

## Critical path
B (more surface) → integration → live use test. Both are small; no split.

## Live-test plan
In a `mktemp -d` scratch dir, with `PYTHONPATH=<worktree>`, through a real shell running `python3 -m notes_cli.cli`:
1. greeting to stdout and to `--out`; 2. `list` in an empty dir; 3. three adds (quoted, unquoted multi-word, unicode) then `list`; 4. `python3 -m json.tool notes.json`; 5. corrupt notes.json then add/list (file unchanged); 6. blank add and bare `add`; 7. a second dir has its own separate notes.

| Severity | Meaning |
|---|---|
| blocker | traceback on a documented command; notes lost or truncated; greeting broken |
| major | wrong order, wrong numbering, notes written outside cwd |
| minor | wording or formatting of messages |
| out of scope | edit/delete/tags; concurrency (L1) |

## Review focus
- **L1:** concurrent `add`s from two processes can lose a note (read-modify-write, no lock). Not fixed; documented in README.
- **L2:** a note containing newlines prints across several lines in `list`. Accepted; documented.
- **L10:** a person literally named `add` or `list` can no longer be greeted. Documented.
- The corrupt file must never be overwritten: A `test_corrupt_file_raises_and_is_untouched`, B `test_corrupt_file_errors_cleanly`.

## Defaults chosen
- Ruling: storage is a JSON array of strings. Why: the plainest format that matches "plain JSON". Cost if wrong: a one-time migration if fields (for example a timestamp) are added.
- Ruling: dispatch on the first argv word, not argparse subparsers. Why: the greeting's positional `name` stays untouched. Cost if wrong: L10.
- Ruling: no `notes` console script/pyproject; usage is `python -m notes_cli.cli`. Why: the repo has no packaging. Cost if wrong: a small follow-up.
- Ruling: `list` numbers its lines; an empty list hints on stderr only. Why: readable, and stdout stays clean for scripts. Cost if wrong: a wording change.
- Ruling: the pre-existing race in `notes_cli/cache.py` (test_cache flaky, 7/20 failures at baseline) is not fixed here. Why: outside scope. Cost if wrong: the suite stays flaky until the owner decides.
