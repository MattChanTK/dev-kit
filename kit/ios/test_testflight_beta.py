"""Tests for kit/ios/testflight_beta.py with made-up answers (no network, no real key). Run by kit/tools/check.sh;
prints failures and one summary line."""
import importlib.util
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
spec = importlib.util.spec_from_file_location("beta", os.path.join(os.path.dirname(__file__), "testflight_beta.py"))
beta = importlib.util.module_from_spec(spec)
spec.loader.exec_module(beta)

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


groups = {"data": [{"id": "g1", "attributes": {"name": "Friends", "isInternalGroup": False}},
                   {"id": "g2", "attributes": {"name": "App Store Connect Users", "isInternalGroup": True}},
                   {"id": "g3", "attributes": {"name": "Public link"}}]}
test("only the external groups get the build", lambda: beta.external_groups(groups) == [("g1", "Friends"), ("g3", "Public link")])
test("no groups is an empty list", lambda: beta.external_groups({}) == [])
test("adding a build to a group", lambda: beta.add_to_group_request("g1", "b9") ==
     ("POST", "/v1/betaGroups/g1/relationships/builds", {"data": [{"type": "builds", "id": "b9"}]}))
test("submitting a build for beta review", lambda: beta.review_request("b9") == ("POST", "/v1/betaAppReviewSubmissions",
     {"data": {"type": "betaAppReviewSubmissions", "relationships": {"build": {"data": {"type": "builds", "id": "b9"}}}}}))

blocked = ' {"errors":[{"code":"ANOTHER_BUILD_IN_REVIEW","status":"422"}]} '
test("422 ANOTHER_BUILD_IN_REVIEW is recognized",
     lambda: beta.another_build_in_review(422, blocked) is True)
test("other 422 is not a review-slot wait",
     lambda: beta.another_build_in_review(422, '{"errors":[{"code":"STATE_ERROR"}]}') is False)
test("200 is not a review-slot wait", lambda: beta.another_build_in_review(200, "") is False)

test("parse_args default does not wait",
     lambda: beta.parse_args(["12"]) == (False, beta.REVIEW_POLL_SECONDS, beta.REVIEW_WAIT_SECONDS, "12"))
test("parse_args wait flag and timings",
     lambda: beta.parse_args(["--wait-for-review-slot", "--poll-interval", "5", "--timeout", "30", "8"]) == (True, 5, 30, "8"))


class Posts:
    def __init__(self, replies):
        self.replies = list(replies)
        self.calls = 0

    def __call__(self):
        self.calls += 1
        return self.replies.pop(0)


def test_wait_then_submit():
    posts = Posts([(422, blocked), (201, "{}")])
    slept = []
    clock = iter([0, 0, 1, 1]).__next__
    code, _ = beta.submit_review(posts, True, 5, 60, sleeper=slept.append, clock=clock)
    return code == 201 and posts.calls == 2 and slept == [5]


def test_no_wait_exits():
    posts = Posts([(422, blocked)])
    try:
        beta.submit_review(posts, False, 5, 60, sleeper=lambda _n: None, clock=lambda: 0)
    except SystemExit as error:
        return posts.calls == 1 and "ANOTHER_BUILD_IN_REVIEW" in str(error)
    return False


def test_timeout_does_not_withdraw():
    posts = Posts([(422, blocked), (422, blocked)])
    times = [0, 11]  # deadline is 0+10; the next clock read is past it

    def clock():
        return times.pop(0) if times else 11

    try:
        beta.submit_review(posts, True, 5, 10, sleeper=lambda _n: None, clock=clock)
    except SystemExit as error:
        text = str(error)
        return posts.calls == 1 and "timed out" in text and "withdrawn" in text and "cancel" not in text.lower()
    return False


def test_review_path_is_post_only():
    method, path, _body = beta.review_request("b9")
    return method == "POST" and "betaAppReviewSubmissions" in path and "DELETE" not in method


test("wait flag retries then submits", test_wait_then_submit)
test("without the flag, 422 fails at once", test_no_wait_exits)
test("timeout does not withdraw the other build", test_timeout_does_not_withdraw)

test("review request never deletes or cancels", test_review_path_is_post_only)

GOOD_NOTES = "What's new in this beta\n- A change testers can try.\n\nGetting started: open the app and try it."

# Generic build-8-shaped fixture (same text as kit/ios/test_testflight_notes.py). No app names.
BUILD8_SHAPED = """What's new in this beta
- A short "How it works" tour shows the first time you open the camera after sign-in. If you already have the app, you'll see it once after this update.
- You can replay tours from the menu under Help: How it works, Food photo tips, and Experimental features.
- Experimental features have clearer names: All photos at once, Keep the whole plate, and Fix photos that look off.
- The welcome screen now shows the app icon.

Getting started: open the app, tap the shutter and move the phone slowly around your dish for a few seconds. Pick a photo, adjust it if you like, and save.
"""


def loc(text, locale="en-US"):
    return {"data": [{"attributes": {"locale": locale, "whatsNew": text}}]}


test("en-US What to Test is read from localizations",
     lambda: beta.en_us_whats_new(loc(GOOD_NOTES)) == GOOD_NOTES)
test("missing en-US What to Test is None",
     lambda: beta.en_us_whats_new(loc(GOOD_NOTES, "fr-FR")) is None)
test("blank en-US What to Test is None",
     lambda: beta.en_us_whats_new(loc("   ")) is None)
test("empty localizations are None", lambda: beta.en_us_whats_new({"data": []}) is None)


FREEFORM = "Bug fixes and internal cleanup. See the last few days of work."


def require_ok(text, lint=False):
    beta.require_whats_new(text, [], lint)
    return True


def require_missing():
    try:
        beta.require_whats_new(None, [], False)
    except SystemExit as error:
        text = str(error)
        return "missing" in text.lower() and "withdrawn" in text and "cancel" not in text.lower()
    return False


def require_dirty_when_enabled():
    try:
        beta.require_whats_new(FREEFORM, [], True)
    except SystemExit as error:
        text = str(error)
        return "failed lint" in text and "withdrawn" in text and "cancel" not in text.lower()
    return False


test("default: empty What to Test refuses submit and does not withdraw", require_missing)
test("default: non-template What to Test allows submit", lambda: require_ok(FREEFORM, False))
test("lint on: recommended-template text allows submit", lambda: require_ok(GOOD_NOTES, True))
test("lint on: build-8-shaped What to Test allows submit", lambda: require_ok(BUILD8_SHAPED, True))
test("lint on: a template violation refuses submit and does not withdraw", require_dirty_when_enabled)


print(f"FAILED {failures} of {count} tool checks" if failures else f"PASS {count} tool checks")
raise SystemExit(1 if failures else 0)
