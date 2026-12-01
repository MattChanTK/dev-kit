"""Tests for kit/ios/testflight_notes.py lint (no network, no real key). Run by kit/tools/check.sh;
prints failures and one summary line."""
import importlib.util
import os
import sys
import tempfile

spec = importlib.util.spec_from_file_location("notes", os.path.join(os.path.dirname(__file__), "testflight_notes.py"))
notes = importlib.util.module_from_spec(spec)
spec.loader.exec_module(notes)

failures, count = 0, 0


def test(name, check):
    global failures, count
    count += 1
    try:
        if check() is not True:
            failures += 1
            print(f"FAIL {name}")
    except Exception as error:
        failures += 1
        print(f"FAIL {name}: {error!r}")


# Same shape as the approved What to Test style: heading, user-visible bullets, Getting started.
# Generic wording, no product names.
BUILD8_SHAPED = """What's new in this beta
- A short "How it works" tour shows the first time you open the camera after sign-in. If you already have the app, you'll see it once after this update.
- You can replay tours from the menu under Help: How it works, Food photo tips, and Experimental features.
- Experimental features have clearer names: All photos at once, Keep the whole plate, and Fix photos that look off.
- The welcome screen now shows the app icon.

Getting started: open the app, tap the shutter and move the phone slowly around your dish for a few seconds. Pick a photo, adjust it if you like, and save."""

MINIMAL = "What's new in this beta\n- A change testers can try.\n\nGetting started: open the app and try it."


test("build-8-shaped What to Test passes lint", lambda: notes.lint_what_to_test(BUILD8_SHAPED) == [])
test("a missing feedback line still passes", lambda: notes.lint_what_to_test(MINIMAL) == [])


def has_problem(text, needle, forbid=None):
    problems = notes.lint_what_to_test(text, forbid)
    return any(needle in p for p in problems) and problems != []


test("missing heading fails", lambda: has_problem("- A change.\n\nGetting started: try it.", "heading"))
test("missing bullet fails", lambda: has_problem("What's new in this beta\nA change.\n\nGetting started: try it.", "bullet"))
test("missing Getting started fails", lambda: has_problem("What's new in this beta\n- A change.", "Getting started"))
test("#<number> fails", lambda: has_problem(MINIMAL + " See #12.", "#<number>"))
test("PR <number> fails", lambda: has_problem(MINIMAL + " See PR 12.", "PR <number>"))
test("ticket id ABC-123 fails", lambda: has_problem(MINIMAL + " See REL-15.", "ticket"))
test("SHA-like hex token fails", lambda: has_problem(MINIMAL + " d18f988 landed.", "SHA-like"))
test("defaced is not a SHA", lambda: notes.lint_what_to_test(MINIMAL.replace("try it.", "try the defaced copy.")) == [])
test("KIT_WHAT_TO_TEST_FORBID word fails when present",
     lambda: has_problem(MINIMAL + " Do not mention secretword here.", "secretword", ["secretword"]))
test("KIT_WHAT_TO_TEST_FORBID is ignored when the word is absent",
     lambda: notes.lint_what_to_test(MINIMAL, ["secretword"]) == [])
test("forbid_words splits a comma list",
     lambda: notes.forbid_words(" secretword, internal ") == ["secretword", "internal"])


def lint_cli_pass():
    from io import StringIO
    with tempfile.TemporaryDirectory() as folder:
        whats = os.path.join(folder, "whats-new.txt")
        footer = os.path.join(folder, "new-testers.txt")
        open(whats, "w").write("What's new in this beta\n- A change testers can try.\n")
        open(footer, "w").write("Getting started: open the app and try it.")
        saved, notes.NEW_TESTERS_FILE = notes.NEW_TESTERS_FILE, footer
        buf, stdout = StringIO(), sys.stdout
        sys.stdout = buf
        try:
            notes.lint_cli(whats, [])
            code = 0
        except SystemExit as error:
            code = error.code if isinstance(error.code, int) else 1
        finally:
            sys.stdout = stdout
            notes.NEW_TESTERS_FILE = saved
        return code == 0 and "PASS" in buf.getvalue() and "characters" in buf.getvalue()


def lint_cli_fail_prints_count():
    with tempfile.TemporaryDirectory() as folder:
        whats = os.path.join(folder, "whats-new.txt")
        footer = os.path.join(folder, "new-testers.txt")
        open(whats, "w").write("just a changelog\n")
        open(footer, "w").write("Getting started: open the app and try it.")
        saved, notes.NEW_TESTERS_FILE = notes.NEW_TESTERS_FILE, footer
        # Capture print by redirecting stdout
        from io import StringIO
        buf = StringIO()
        stdout = sys.stdout
        sys.stdout = buf
        try:
            notes.lint_cli(whats, [])
            code = 0
        except SystemExit as error:
            code = error.code if isinstance(error.code, int) else 1
        finally:
            sys.stdout = stdout
            notes.NEW_TESTERS_FILE = saved
        out = buf.getvalue()
        return code == 1 and "characters" in out and "FAIL" in out and "PASS" not in out.split("FAIL")[0]


test("--lint of a good file prints PASS", lint_cli_pass)
test("--lint of a bad file prints FAIL and a character count", lint_cli_fail_prints_count)

print(f"FAILED {failures} of {count} tool checks" if failures else f"PASS {count} tool checks")
raise SystemExit(1 if failures else 0)
