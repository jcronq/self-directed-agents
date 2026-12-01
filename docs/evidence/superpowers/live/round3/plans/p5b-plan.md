# Plan: add `notes add TEXT` / `notes list` to the CLI

## Effort level
Solid (set by the owner).

## Goal and spec
Add a notes feature to the CLI. Spec = the owner's brainstorm answers (2026-11-30), verbatim constraints:
- stored in a plain JSON file `notes.json` in the current directory
- newest last
- no edit/delete/tags
- keep the existing greeting behaviour working

## File map
| File | Responsibility | Package |
|---|---|---|
| `notes_cli/store.py` (new) | read/append `notes.json` | S |
| `tests/test_store.py` (new) | store unit tests | S |
| `notes_cli/cli.py` | dispatch `add`/`list` vs greeting | C |
| `tests/test_cli.py` | CLI tests incl. greeting regression | C |
| `README.md` | usage docs | C |
| `.gitignore` | ignore `notes.json` | S |

## Packages

### S: storage
- **brief:** stdlib-only module that loads and appends notes in a JSON file.
- **owned_files:** `notes_cli/store.py`, `tests/test_store.py`, `.gitignore` (add `notes.json`)
- **consumes:** nothing.
- **provides:**
  - `NOTES_FILE = "notes.json"`
  - `class NotesFileError(Exception)`: raised when the file exists but cannot be read as UTF-8 (`UnicodeDecodeError`), is not valid JSON (including a zero-byte file), or is not a list of strings. Message names the path. Other `OSError`s propagate.
  - `load_notes(path: str | os.PathLike = NOTES_FILE) -> list[str]`: missing file → `[]`; otherwise the stored list, oldest first.
  - `add_note(text: str, path: str | os.PathLike = NOTES_FILE) -> int`: appends `text` at the end, returns new count. Raises `NotesFileError` on a bad existing file **without modifying it**. Writes UTF-8, `ensure_ascii=False`, `indent=2`, trailing newline, atomically (temp file in the same directory + `os.replace`).
- **acceptance criteria** (`python3 -m pytest -q tests/test_store.py` all pass), tests:
  - `test_load_missing_returns_empty`: `load_notes(tmp/"notes.json") == []`.
  - `test_add_then_load_order`: add "a","b","c" → `load_notes == ["a","b","c"]`, return values 1,2,3.
  - `test_file_is_plain_json_list`: after adding "x", `json.loads(file.read_text("utf-8")) == ["x"]`.
  - `test_unicode_roundtrip`: "café ✓" stored literally (the raw file text contains "café ✓").
  - `test_corrupt_file_raises_and_is_untouched`: file contains `{not json` → `add_note` raises `NotesFileError`; file bytes unchanged; `load_notes` raises too.
  - `test_non_list_json_raises`: file `{"a":1}` and `[1,2]` → `load_notes` and `add_note` raise `NotesFileError`; file bytes unchanged.
  - `test_empty_and_non_utf8_raise`: zero-byte file and file bytes `b"\xff\xfe"` → `load_notes` raises `NotesFileError`.
  - `test_default_path_is_cwd`: `monkeypatch.chdir(tmp)`; `add_note("x")` creates `tmp/"notes.json"`.
  - `test_no_temp_files_left`: after `add_note`, the directory contains only `notes.json`.
- **dependencies:** none. **Leftover ids:** L1–L9 (only those used are defined, in DECISIONS.md).

### C: CLI
- **brief:** route `notes add TEXT...` and `notes list` to the store, while every other invocation keeps the existing greeting parser unchanged.
- **owned_files:** `notes_cli/cli.py`, `tests/test_cli.py`, `README.md`
- **consumes:** S's interface above (`add_note`, `load_notes`, `NotesFileError`), imported as `from notes_cli import store`.
- **provides:** `main(argv=None) -> int` (0 success; argparse usage errors exit 2 as today; `NotesFileError` → message on stderr starting `notes: error: `, return 1). The `__main__` block becomes `sys.exit(main())`.
- **dispatch rule:** let `args = sys.argv[1:] if argv is None else argv`. If `args` is non-empty and `args[0] in ("add", "list")`, parse with the notes subcommand parser. Otherwise use the existing greeting parser unchanged. Greeting someone literally named `add` or `list` uses `notes -- add`.
- **behaviour:**
  - `add`: `text` is `nargs="+"`, joined with single spaces. Text that is empty after `.strip()` → usage error (exit 2), nothing written. Stores the joined text as given (not stripped). Prints `Added note N.`
  - `list`: no extra args. Prints each note as `N. text` (1-based, oldest first). No notes → prints `No notes yet.`
- **acceptance criteria** (`python3 -m pytest -q tests/test_cli.py` all pass; existing 3 tests unchanged). Tests use `monkeypatch.chdir(tmp_path)` and `capsys`:
  - `test_greeting_stdout`: `main(["Ann"])` returns 0 and prints `Hello, Ann!\n`.
  - `test_greeting_out_file`: `main(["Ann","--out","h.txt"])` → file text `Hello, Ann!\n`.
  - `test_greeting_name_add_via_double_dash`: `main(["--","add"])` prints `Hello, add!\n`, no notes.json created.
  - `test_add_and_list`: add "buy milk", then `main(["add","call","mom"])`; `list` prints `1. buy milk\n2. call mom\n`; add printed `Added note 1.` / `Added note 2.`
  - `test_list_empty`: prints `No notes yet.\n`, returns 0, no file created.
  - `test_add_blank_rejected`: `main(["add","  "])` raises `SystemExit` code 2; no notes.json.
  - `test_add_missing_text`: `main(["add"])` → `SystemExit` 2.
  - `test_list_extra_arg`: `main(["list","x"])` → `SystemExit` 2.
  - `test_corrupt_file_reported`: notes.json = `{bad`; `main(["list"])` and `main(["add","x"])` return 1, stderr starts `notes: error: `, file unchanged.
  - `test_module_entrypoint`: `subprocess.run([sys.executable,"-m","notes_cli.cli","add","hi"], cwd=tmp_path, env with PYTHONPATH=repo root)` returns 0 and notes.json == `["hi"]`.
  - `test_module_entrypoint_error`: same subprocess with notes.json = `{bad` and `list` → returncode 1, stderr starts `notes: error: `.
- **README:** document greeting usage (unchanged), `add`, `list`, `notes.json` in cwd, and the `--` escape for greeting a name `add`/`list`, and `notes add -- -x` for a note starting with `-`. `notes -h` stays the greeting help (Ruling in DECISIONS.md); README is the notes doc.
- **dependencies:** S's interface (fixed above). C may start at once; write tests against the interface, and run them once S lands. **Leftover ids:** L10–L19.

## Waves
Superseded during execution: C started from S's finished branch (process ruling in docs/DECISIONS.md).
| Wave | Packages | Starts when |
|---|---|---|
| 1 | S, C | now (interface fixed in this plan) |

## Critical path
C (more tests plus README) → integration → live test. S is short.

## Live-test plan
Shell in a fresh `mktemp -d`, `PYTHONPATH=<checkout> python3 -m notes_cli.cli ...`. Scenarios: greeting (stdout and `--out`); list empty; add 3 incl. unquoted multi-word and unicode; list order; `cat notes.json | python3 -m json.tool`; corrupt file then add/list (file unchanged); blank add; `-- add`; `--help`.

| Severity | Meaning |
|---|---|
| blocker | traceback, data loss or overwrite of notes.json, greeting broken |
| major | wrong order/output, notes written outside cwd, confusing error |
| minor | wording/format polish |
| out of scope | `cache.py` race (pre-existing) |

## Review focus
- Corrupt file overwritten on add → S `test_corrupt_file_raises_and_is_untouched`, C `test_corrupt_file_reported`.
- Greeting regressions, including `--out` and the name `add` → C greeting tests.
- Notes command run by the module entry point returns a non-zero exit on error → C `test_module_entrypoint` covers success; the error path is checked via `main` return value.
- Concurrent `add` from two processes may lose one note (read-modify-write). Not tested; leftover L1.

## Defaults chosen
See `docs/DECISIONS.md`.
