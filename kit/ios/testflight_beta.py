#!/usr/bin/env python3
"""Sends a TestFlight build to the external testers (the public-link and invited beta testers) through App Store Connect.

    python3 kit/ios/testflight_beta.py                  # the latest upload on App Store Connect
    python3 kit/ios/testflight_beta.py <build number>   # another build
    python3 kit/ios/testflight_beta.py --wait-for-review-slot [--poll-interval N] [--timeout N] [build number]

Waits for Apple to finish processing the build (up to 30 minutes), adds it to every external beta group, and submits
it for Apple's beta review (a new version needs one; Apple then releases it to the groups by itself). Internal testers
get builds without this. Refuses to submit if the build's en-US What to Test is missing or blank. If
KIT_WHAT_TO_TEST_LINT=1, it also refuses when the text fails the recommended-template lint in
kit/ios/testflight_notes.py. It never withdraws or cancels a build. Uses the same key as kit/ios/pull_testflight_feedback.py.
It's what testers get: ask the user first.

--wait-for-review-slot is opt-in. If App Store Connect returns 422 ANOTHER_BUILD_IN_REVIEW, it polls until that
slot is free, then submits this build. It never withdraws or cancels the other build. Default is to fail at once,
same as before. --poll-interval and --timeout are seconds (defaults: 60 and 7200) and only apply with the flag.
"""
import os
import sys
import time
import urllib.parse

sys.path.insert(0, os.path.dirname(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
from kit_env import load_kit_env  # noqa: E402
load_kit_env()   # KIT_WHAT_TO_TEST_* from kit.env / kit.ios.env
import asc_build_number  # noqa: E402
import pull_testflight_feedback as asc  # noqa: E402
import testflight_notes as notes  # noqa: E402

WAIT_SECONDS, POLL_SECONDS = 1800, 30
REVIEW_POLL_SECONDS, REVIEW_WAIT_SECONDS = 60, 7200
ANOTHER_BUILD = "ANOTHER_BUILD_IN_REVIEW"


def external_groups(answer):
    """(id, name) of each group that isn't App Store Connect's internal one."""
    return [(g["id"], (g.get("attributes") or {}).get("name", "?")) for g in answer.get("data") or []
            if not (g.get("attributes") or {}).get("isInternalGroup")]


def add_to_group_request(group_id, build_id):
    return "POST", f"/v1/betaGroups/{group_id}/relationships/builds", {"data": [{"type": "builds", "id": build_id}]}


def review_request(build_id):
    return "POST", "/v1/betaAppReviewSubmissions", {"data": {
        "type": "betaAppReviewSubmissions", "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}}


def another_build_in_review(code, body):
    """True when App Store Connect refuses because a different build is already in beta review."""
    return int(code) == 422 and ANOTHER_BUILD in (body or "").upper()


def en_us_whats_new(localizations):
    """en-US What to Test text from a betaBuildLocalizations list, or None if missing or blank."""
    for item in (localizations or {}).get("data") or []:
        attrs = item.get("attributes") or {}
        if attrs.get("locale") == notes.LOCALE:
            text = attrs.get("whatsNew")
            if text is None or not str(text).strip():
                return None
            return text
    return None


def require_whats_new(text, forbid=None, lint=False):
    """Stop if What to Test is missing. If lint is on, also stop when it fails the recommended template. Never withdraws a build."""
    if text is None or not str(text).strip():
        sys.exit("What to Test is missing for this build; set it with kit/ios/testflight_notes.py first. Nothing was withdrawn.")
    if lint:
        problems = notes.lint_what_to_test(text, forbid)
        if problems:
            sys.exit("What to Test failed lint: " + "; ".join(problems) + ". Nothing was withdrawn.")


def submit_review(post, wait, interval, timeout, sleeper=time.sleep, clock=time.time):
    """Call post() until the review is accepted. post returns (status, body). Never withdraws a build."""
    deadline = clock() + timeout
    while True:
        code, body = post()
        if 200 <= int(code) < 300:
            return code, body
        if wait and another_build_in_review(code, body):
            if clock() >= deadline:
                sys.exit("Another build is still in review; timed out. Nothing was withdrawn.")
            print("Another build is in review; waiting for a slot (not withdrawing it).")
            sleeper(interval)
            continue
        sys.exit(f"App Store Connect said HTTP {code}: {(body or '')[:400]}")


def parse_args(argv):
    wait = False
    interval = REVIEW_POLL_SECONDS
    timeout = REVIEW_WAIT_SECONDS
    number = None
    args = list(argv)
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-h", "--help"):
            sys.exit(__doc__)
        elif a == "--wait-for-review-slot":
            wait = True
        elif a == "--poll-interval":
            i += 1
            if i >= len(args):
                sys.exit("testflight_beta.py: --poll-interval needs a value in seconds")
            interval = int(args[i])
        elif a == "--timeout":
            i += 1
            if i >= len(args):
                sys.exit("testflight_beta.py: --timeout needs a value in seconds")
            timeout = int(args[i])
        elif a.startswith("-"):
            sys.exit(__doc__)
        elif number is None:
            number = a
        else:
            sys.exit(__doc__)
        i += 1
    if interval <= 0 or timeout <= 0:
        sys.exit("testflight_beta.py: --poll-interval and --timeout must be positive")
    return wait, interval, timeout, number


def main(argv):
    wait, interval, timeout, number = parse_args(argv)
    if number is None:
        number = str(asc_build_number.latest_uploaded())
    env = {**asc.load_env(), **{k: v for k, v in os.environ.items() if k.isupper()}}
    key_id, issuer, bundle = env.get("ASC_KEY_ID"), env.get("ASC_ISSUER_ID"), env.get("APPLE_BUNDLE_ID")
    if not (key_id and issuer and bundle):
        sys.exit("Missing ASC_KEY_ID, ASC_ISSUER_ID or APPLE_BUNDLE_ID in .env.local")
    key_path = os.path.expanduser(f"~/.appstoreconnect/private_keys/AuthKey_{key_id}.p8")
    auth = lambda: asc.token(key_id, issuer, key_path)   # a fresh token each call: the wait outlasts one
    apps = asc.get("/v1/apps?" + urllib.parse.urlencode({"filter[bundleId]": bundle}), auth()).get("data") or []
    if not apps:
        sys.exit("No app with that bundle ID on App Store Connect")
    app_id = apps[0]["id"]
    query = urllib.parse.urlencode({"filter[app]": app_id, "filter[version]": number, "limit": 1})
    deadline = time.time() + WAIT_SECONDS
    while True:
        builds = asc.get(f"/v1/builds?{query}", auth()).get("data") or []
        state = builds and (builds[0].get("attributes") or {}).get("processingState")
        if state == "VALID":
            break
        if state in ("FAILED", "INVALID"):
            sys.exit(f"Build {number} is {state} on App Store Connect")
        if time.time() > deadline:
            sys.exit(f"Build {number} is still {state or 'not listed'}; try again later")
        time.sleep(POLL_SECONDS)
    build_id = builds[0]["id"]
    localizations = asc.get(f"/v1/builds/{build_id}/betaBuildLocalizations", auth())
    require_whats_new(en_us_whats_new(localizations), notes.forbid_words(), notes.lint_enabled())
    groups = external_groups(asc.get(f"/v1/apps/{app_id}/betaGroups?limit=50", auth()))
    if not groups:
        sys.exit("No external beta group on App Store Connect")
    for group_id, _ in groups:
        notes.send(*add_to_group_request(group_id, build_id), auth())
    method, path, body = review_request(build_id)

    def post():
        return notes.exchange(method, path, body, auth())

    submit_review(post, wait, interval, timeout)
    print(f"Build {number} added to {', '.join(name for _, name in groups)} and submitted for beta review")


if __name__ == "__main__":
    main(sys.argv[1:])
