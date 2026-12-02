#!/usr/bin/env python3
"""Sets a TestFlight build's "What to Test" text (what testers read) through App Store Connect.

    python3 kit/ios/testflight_notes.py <text file>                  # the latest upload on App Store Connect
    python3 kit/ios/testflight_notes.py <build number> <text file>   # another build
    python3 kit/ios/testflight_notes.py --lint <text file>           # compose and lint only: no network

The text file says what's new in this build; the getting-started text for new testers (docs/testflight_new_testers.txt)
is added after it every time. Each app writes its own notes. A recommended heading-plus-bullets template is in
templates/ios/AGENTS.ios.md. Apple's 4000-character limit always applies.

By default there are no format rules. Set KIT_WHAT_TO_TEST_LINT=1 in kit.ios.env to enforce the recommended
template: a "What's new in this beta" heading and at least one "- " or "• " bullet in the app's own notes (before
the footer); no "#12", "PR 12", ticket ids like ABC-123, or SHA-like hex tokens. Optional KIT_WHAT_TO_TEST_FORBID
is a comma-separated list of extra forbidden words (only when the lint is on). The lint can false-positive on
words like COVID-19, ISO-8601, or cafe123. --lint always prints the character count and the recommended-template
result; it exits nonzero only when the lint is enabled. It does not talk to App Store Connect.
Finds the build (waits up to 10 minutes for Apple to list it), then adds or replaces its en-US text. Uses the same
key as kit/ios/pull_testflight_feedback.py. It's what testers see: ask the user first.
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
from kit_env import load_kit_env  # noqa: E402
load_kit_env()   # KIT_WHAT_TO_TEST_* from kit.env / kit.ios.env
import asc_build_number  # noqa: E402
import pull_testflight_feedback as asc  # noqa: E402

LOCALE = "en-US"
WAIT_SECONDS, POLL_SECONDS = 600, 20
MAX_TEXT_CHARACTERS = 4000   # App Store Connect's limit for What to Test
NEW_TESTERS_FILE = os.path.join(os.path.dirname(__file__), "..", "..", "docs", "testflight_new_testers.txt")
HEADING = "What's new in this beta"
TICKET_RE = re.compile(r"\b[A-Z]{2,5}-\d+\b")
PR_RE = re.compile(r"\bPR\s+\d+\b", re.I)
HASH_NUM_RE = re.compile(r"#\d{2,}")
# SHA-like: 7-40 hex characters, at least one digit, at least one letter (so "defaced" and "1234567" pass).
SHA_RE = re.compile(r"\b(?=[0-9a-f]*[0-9])(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b", re.I)
BULLET_RE = re.compile(r"(?m)^[-•] ")


def forbid_words(raw=None):
    """Words from KIT_WHAT_TO_TEST_FORBID (comma-separated). Empty if unset."""
    if raw is None:
        raw = os.environ.get("KIT_WHAT_TO_TEST_FORBID", "")
    return [w.strip() for w in raw.split(",") if w.strip()]


def lint_enabled(raw=None):
    """True when kit.ios.env (or kit.env) sets KIT_WHAT_TO_TEST_LINT to 1, true, or yes."""
    if raw is None:
        raw = os.environ.get("KIT_WHAT_TO_TEST_LINT", "")
    return raw.strip().lower() in ("1", "true", "yes")


def lint_what_to_test(text, forbid=None, notes=None):
    """Problems in What to Test text. An empty list means it passes. No I/O.

    Heading and bullets are checked on notes (the app's own file, before the footer is added)
    when notes is given, otherwise on text. Forbid rules run on text (the composed notes+footer
    when that is what was passed).
    """
    text = text or ""
    structure = notes if notes is not None else text
    problems = []
    if HEADING not in structure:
        problems.append('needs a "What\'s new in this beta" heading')
    if not BULLET_RE.search(structure):
        problems.append("needs at least one bullet starting with '- ' or '• '")
    if HASH_NUM_RE.search(text):
        problems.append("forbids '#<number>'")
    if PR_RE.search(text):
        problems.append("forbids 'PR <number>'")
    if TICKET_RE.search(text):
        problems.append("forbids ticket ids like ABC-123")
    if SHA_RE.search(text):
        problems.append("forbids SHA-like hex tokens")
    for word in forbid or []:
        if re.search(r"\b" + re.escape(word) + r"\b", text, re.I):
            problems.append(f"forbids {word!r} (KIT_WHAT_TO_TEST_FORBID)")
    return problems


def full_text(whats_new, new_testers):
    """What testers read: this build's text, then the getting-started text. Too long for Apple stops here."""
    text = f"{whats_new.strip()}\n\n{new_testers.strip()}"
    if len(text) > MAX_TEXT_CHARACTERS:
        sys.exit(f"What to Test is {len(text)} characters; App Store Connect allows {MAX_TEXT_CHARACTERS}")
    return text


def localization_request(build_id, text, existing_id=None):
    """(method, path, body) that sets the text: replaces the build's existing text, or adds the first."""
    attributes = {"whatsNew": text}
    if existing_id:
        return "PATCH", f"/v1/betaBuildLocalizations/{existing_id}", {
            "data": {"type": "betaBuildLocalizations", "id": existing_id, "attributes": attributes}}
    return "POST", "/v1/betaBuildLocalizations", {"data": {
        "type": "betaBuildLocalizations", "attributes": {**attributes, "locale": LOCALE},
        "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}}


def exchange(method, path, body, auth):
    """POST or PATCH App Store Connect. Returns (status, body text). Does not exit."""
    request = urllib.request.Request(asc.API + path, data=json.dumps(body).encode(), method=method,
                                     headers={"Authorization": f"Bearer {auth}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            data = response.read()
            return response.status, (data.decode() if data else "")
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode(errors="replace")


def send(method, path, body, auth):
    code, text = exchange(method, path, body, auth)
    if int(code) >= 400:
        sys.exit(f"App Store Connect said HTTP {code}: {text[:400]}")
    return json.loads(text) if text else {}   # adding to a group answers 204, no body


def parse_args(argv):
    if argv and argv[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if argv and argv[0] == "--lint":
        if len(argv) != 2:
            sys.exit(__doc__)
        return True, None, argv[1]
    if len(argv) == 1:
        return False, None, argv[0]
    if len(argv) == 2:
        return False, argv[0], argv[1]
    sys.exit(__doc__)


def lint_cli(path, forbid=None, require=False):
    """Compose and report the recommended-template result. No network.

    Always prints the character count and PASS or FAIL. Exits 1 only when require
    is true (KIT_WHAT_TO_TEST_LINT is on) and the text fails the recommended rules.
    """
    whats = open(path).read()
    text = full_text(whats, open(NEW_TESTERS_FILE).read())
    problems = lint_what_to_test(text, forbid, notes=whats)
    print(f"What to Test: {len(text)} characters")
    if problems:
        for problem in problems:
            print(f"FAIL {problem}")
        if require:
            raise SystemExit(1)
        print("advisory only; set KIT_WHAT_TO_TEST_LINT=1 to make this fail the command")
        return
    print("PASS")


def main(argv):
    lint_only, number, path = parse_args(argv)
    forbid = forbid_words()
    require = lint_enabled()
    if lint_only:
        lint_cli(path, forbid, require)
        return
    if number is None:
        number = str(asc_build_number.latest_uploaded())
    whats = open(path).read()
    text = full_text(whats, open(NEW_TESTERS_FILE).read())
    if require:
        problems = lint_what_to_test(text, forbid, notes=whats)
        if problems:
            sys.exit("What to Test failed lint: " + "; ".join(problems))
    env = {**asc.load_env(), **{k: v for k, v in os.environ.items() if k.isupper()}}
    key_id, issuer, bundle = env.get("ASC_KEY_ID"), env.get("ASC_ISSUER_ID"), env.get("APPLE_BUNDLE_ID")
    if not (key_id and issuer and bundle):
        sys.exit("Missing ASC_KEY_ID, ASC_ISSUER_ID or APPLE_BUNDLE_ID in .env.local")
    key_path = os.path.expanduser(f"~/.appstoreconnect/private_keys/AuthKey_{key_id}.p8")
    auth = asc.token(key_id, issuer, key_path)
    apps = asc.get("/v1/apps?" + urllib.parse.urlencode({"filter[bundleId]": bundle}), auth).get("data") or []
    if not apps:
        sys.exit("No app with that bundle ID on App Store Connect")
    query = urllib.parse.urlencode({"filter[app]": apps[0]["id"], "filter[version]": number, "limit": 1})
    deadline = time.time() + WAIT_SECONDS
    while True:
        builds = asc.get(f"/v1/builds?{query}", auth).get("data") or []
        if builds:
            break
        if time.time() > deadline:
            sys.exit(f"Build {number} isn't listed yet; try again in a few minutes")
        time.sleep(POLL_SECONDS)
    build = builds[0]
    existing = asc.get(f"/v1/builds/{build['id']}/betaBuildLocalizations", auth).get("data") or []
    match = next((l["id"] for l in existing if (l.get("attributes") or {}).get("locale") == LOCALE), None)
    send(*localization_request(build["id"], text, match), asc.token(key_id, issuer, key_path))
    state = (build.get("attributes") or {}).get("processingState", "?")
    print(f"Set What to Test for build {number} ({state})")


if __name__ == "__main__":
    main(sys.argv[1:])
