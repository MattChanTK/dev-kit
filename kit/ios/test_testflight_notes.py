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


# Same shape as the recommended What to Test style: heading and user-visible bullets. Generic wording, no product names.
REALISTIC_NOTES = """What's new in this beta
- A short "How it works" tour shows the first time you open the camera after sign-in. If you already have the app, you'll see it once after this update.
- You can replay tours from the menu under Help: How it works, Food photo tips, and Experimental features.
- Experimental features have clearer names: All photos at once, Keep the whole plate, and Fix photos that look off.
- The welcome screen now shows the app icon.

Getting started: open the app, tap the shutter and move the phone slowly around your dish for a few seconds. Pick a photo, adjust it if you like, and save."""

MINIMAL = "What's new in this beta\n- A change testers can try."


test("realistic What to Test passes lint", lambda: notes.lint_what_to_test(REALISTIC_NOTES) == [])
test("a missing feedback line still passes", lambda: notes.lint_what_to_test(MINIMAL) == [])


def has_problem(text, needle, forbid=None, app_notes=None):
    problems = notes.lint_what_to_test(text, forbid, notes=app_notes)
    return any(needle in p for p in problems) and problems != []


test("missing heading fails", lambda: has_problem("- A change.", "heading"))
test("missing bullet fails", lambda: has_problem("What's new in this beta\nA change.", "bullet"))
test("a footer that has the heading and bullets does not satisfy the app-notes check",
     lambda: has_problem("just a changelog\nWhat's new in this beta\n- A change.", "heading",
                         app_notes="just a changelog"))
test("#12 fails", lambda: has_problem(MINIMAL + " See #12.", "#<number>"))
test("#1 is allowed", lambda: notes.lint_what_to_test(MINIMAL + " Our #1 pick.") == [])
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


def run_lint_cli(whats_new, footer_text, require):
    from io import StringIO
    with tempfile.TemporaryDirectory() as folder:
        whats = os.path.join(folder, "whats-new.txt")
        footer = os.path.join(folder, "new-testers.txt")
        open(whats, "w").write(whats_new)
        open(footer, "w").write(footer_text)
        saved, notes.NEW_TESTERS_FILE = notes.NEW_TESTERS_FILE, footer
        buf, stdout = StringIO(), sys.stdout
        sys.stdout = buf
        try:
            notes.lint_cli(whats, [], require)
            code = 0
        except SystemExit as error:
            code = error.code if isinstance(error.code, int) else 1
        finally:
            sys.stdout = stdout
            notes.NEW_TESTERS_FILE = saved
        return code, buf.getvalue()


def lint_cli_pass():
    code, out = run_lint_cli("What's new in this beta\n- A change testers can try.\n",
                             "Getting started: open the app and try it.", False)
    return code == 0 and "PASS" in out and "characters" in out


def lint_cli_advisory():
    code, out = run_lint_cli("just a changelog\n", "Getting started: open the app and try it.", False)
    return code == 0 and "characters" in out and "FAIL" in out and "advisory" in out


def lint_cli_required_fails():
    code, out = run_lint_cli("just a changelog\n", "Getting started: open the app and try it.", True)
    return code == 1 and "characters" in out and "FAIL" in out


test("KIT_WHAT_TO_TEST_LINT=1/true/yes enables the lint",
     lambda: notes.lint_enabled("1") and notes.lint_enabled("true") and notes.lint_enabled("YES")
     and not notes.lint_enabled("") and not notes.lint_enabled("0"))
test("--lint of a good file prints PASS and exits 0", lint_cli_pass)
test("--lint of a non-template file is advisory (exit 0) when lint is off", lint_cli_advisory)
test("--lint of a non-template file exits 1 when lint is on", lint_cli_required_fails)

print(f"FAILED {failures} of {count} tool checks" if failures else f"PASS {count} tool checks")
raise SystemExit(1 if failures else 0)
