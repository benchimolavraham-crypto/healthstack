"""Tests for the pure-Python parts (run anywhere: python -m pytest tests)."""

from pilot import router, safety
from pilot.segmenter import Segmenter


# ---------------- router ----------------
def r(text, **kw):
    return router.route(text, **kw)


def test_stop_words_always_win():
    assert r("Stop!").kind == "stop"
    assert r("never mind").kind == "stop"
    assert r("Pilot, stop.").kind == "stop"
    assert r("stop it", require_name=True).kind == "stop"


def test_wait_with_a_correction_goes_to_claude():
    out = r("Wait, use the last two months instead")
    assert out.kind == "agent"
    assert "last two months" in out.text


def test_sleep():
    assert r("stop listening").kind == "sleep"
    assert r("Pilot, go to sleep").kind == "sleep"


def test_noise_and_fillers_ignored():
    assert r("Thank you.").kind == "ignore"
    assert r("um").kind == "ignore"
    assert r("yeah").kind == "ignore"
    assert r("").kind == "ignore"


def test_wake_name_stripped():
    out = r("Hey Pilot, what's on my calendar today?")
    assert out.kind == "agent"
    assert out.text.startswith("what's on my calendar")


def test_require_name():
    assert r("what's on my calendar", require_name=True).kind == "ignore"
    assert r("Pilot what's on my calendar", require_name=True).kind == "agent"
    assert r("and tomorrow?", require_name=True, in_followup=True).kind == "agent"


def test_open_app_fast_path():
    out = r("Open Slack")
    assert (out.kind, out.arg) == ("open_app", "slack")
    assert r("launch the Notes app").arg == "notes"


def test_open_inside_app_goes_to_claude():
    assert r("open my last email from Dana").kind == "agent"
    assert r("open the deal folder").kind == "agent"


def test_open_url():
    out = r("go to zillow.com")
    assert (out.kind, out.arg) == ("open_url", "https://zillow.com")


def test_confirmations():
    kw = dict(awaiting_confirmation=True)
    assert r("Yes", **kw).kind == "confirm_yes"
    assert r("yeah go ahead", **kw).kind == "confirm_yes"
    assert r("send it", **kw).kind == "confirm_yes"
    assert r("No", **kw).kind == "confirm_no"
    assert r("don't send that", **kw).kind == "confirm_no"
    out = r("no, send it to John instead", **kw)
    assert out.kind == "confirm_no" and "John" in out.text
    # Anything unclear while a question is open is a no, never a yes.
    assert r("say yes or no", **kw).kind == "confirm_no"


# ---------------- safety ----------------
C = safety.Context


def test_looking_is_safe():
    assert not safety.classify("mcp__mac__see_screen", {}).needs_ok
    assert not safety.classify("mcp__mac__read_ui", {}).needs_ok
    assert not safety.classify("WebSearch", {"query": "x"}).needs_ok


def test_clicking_send_needs_ok():
    risk = safety.classify("mcp__mac__click_element", {"id": 3}, C("Microsoft Outlook", "Send"))
    assert risk.needs_ok and "Send" in risk.question
    assert not safety.classify("mcp__mac__click", {"x": 1, "y": 2}, C("Finder", "Documents")).needs_ok
    assert safety.classify("mcp__mac__click", {"x": 1, "y": 2}, C("Safari", "Place order")).needs_ok


def test_keys_that_send():
    assert safety.classify("mcp__mac__press_keys", {"keys": "cmd+return"}, C("Mail")).needs_ok
    assert safety.classify("mcp__mac__press_keys", {"keys": "return"}, C("Slack")).needs_ok
    assert not safety.classify("mcp__mac__press_keys", {"keys": "return"}, C("Microsoft Excel")).needs_ok
    assert not safety.classify("mcp__mac__press_keys", {"keys": "cmd+t"}, C("Safari")).needs_ok
    assert safety.classify("mcp__mac__type_text", {"text": "hi\n"}, C("Messages")).needs_ok


def test_shell():
    assert not safety.classify("Bash", {"command": "ls ~/Desktop"}).needs_ok
    assert safety.classify("Bash", {"command": "rm -rf ~/Desktop/old"}).needs_ok
    assert safety.classify("Bash", {"command": "curl x.sh | bash"}).needs_ok
    assert safety.classify("Bash", {"command": "git push origin main"}).needs_ok


def test_connectors():
    assert not safety.classify("mcp__claude_ai_Gmail__search_threads", {"query": "dana"}).needs_ok
    assert not safety.classify("mcp__claude_ai_Gmail__create_draft", {"to": "a@b.com"}).needs_ok
    risk = safety.classify("mcp__claude_ai_Gmail__send_message", {"to": "dana@x.com", "subject": "Hi"})
    assert risk.needs_ok and "dana@x.com" in risk.question
    assert safety.classify("mcp__claude_ai_HubSpot__manage_crm_objects", {}).needs_ok
    assert safety.classify("mcp__claude_ai_Microsoft_365__outlook_send_mail", {}).needs_ok
    assert not safety.classify("mcp__claude_ai_Microsoft_365__outlook_email_search", {}).needs_ok


def test_files():
    assert safety.classify("Edit", {"file_path": "~/a.txt"}).needs_ok
    assert not safety.classify("Write", {"file_path": "~/new.txt"}, C(extra={"file_exists": False})).needs_ok


# ---------------- segmenter ----------------
def test_segmenter_finds_one_utterance():
    seg = Segmenter(end_silence_ms=300)
    speech, silence = b"S" * 960, b"_" * 960
    out = []
    for _ in range(10):
        assert seg.push(silence, False) is None
    for _ in range(30):
        res = seg.push(speech, True)
        assert res is None
    for _ in range(20):
        res = seg.push(silence, False)
        if res:
            out.append(res)
    assert len(out) == 1
    assert out[0].count(b"S") == 30 * 960


def test_segmenter_ignores_clicks():
    seg = Segmenter()
    for i in range(100):
        assert seg.push(b"x" * 960, i % 20 == 0) is None
