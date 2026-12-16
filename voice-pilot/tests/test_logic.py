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


# ---------------- safety (borrowed rules) ----------------
def test_dialog_text_counts():
    ctx = C("Finder", "OK — dialog says: Delete “Q3 report”? This can't be undone.")
    assert safety.classify("mcp__mac__click_element", {"id": 2}, ctx).needs_ok


def test_backing_out_is_always_safe():
    ctx = C("Finder", "Cancel — dialog says: Delete “Q3 report”?")
    assert not safety.classify("mcp__mac__click_element", {"id": 3}, ctx).needs_ok
    assert not safety.classify("mcp__mac__click", {"x": 1, "y": 1}, C("Mail", "Don't Send")).needs_ok


def test_return_in_form_fields():
    form = C("Safari", extra={"focused_role": "AXTextField", "focused_subrole": "", "focused_label": "Email"})
    search = C("Safari", extra={"focused_role": "AXTextField", "focused_subrole": "AXSearchField", "focused_label": ""})
    address = C("Google Chrome", extra={"focused_role": "AXTextField", "focused_subrole": "", "focused_label": "Address and search bar"})
    body = C("Microsoft Word", extra={"focused_role": "AXTextArea", "focused_subrole": "", "focused_label": ""})
    assert safety.classify("mcp__mac__press_keys", {"keys": "return"}, form).needs_ok
    assert safety.classify("mcp__mac__type_text", {"text": "me@x.com\n"}, form).needs_ok
    assert not safety.classify("mcp__mac__press_keys", {"keys": "return"}, search).needs_ok
    assert not safety.classify("mcp__mac__press_keys", {"keys": "return"}, address).needs_ok
    assert not safety.classify("mcp__mac__type_text", {"text": "line one\nline two"}, body).needs_ok


def test_batch_and_pointing_are_gated_per_step():
    assert not safety.classify("mcp__mac__do_steps", {"steps": [{"action": "click", "x": 1, "y": 1}]}).needs_ok
    assert not safety.classify("mcp__mac__point_at", {"x": 1, "y": 1, "text": "here"}).needs_ok


# ---------------- instant commands ----------------
def test_instant_commands():
    assert r("next tab").arg == "ctrl+tab"
    assert r("Pilot, go back please").arg == "cmd+["
    out = r("scroll down a little")
    assert (out.kind, out.arg) == ("scroll", "3")
    assert r("scroll up").arg == "-10"
    assert r("a little more").kind == "again"
    # Single ambiguous words stay with Claude (or get ignored), never instant.
    assert r("back").kind == "agent"
    assert r("copy").kind == "agent"
    assert r("[BLANK_AUDIO]").kind == "ignore"


# ---------------- segmenter ----------------
S, Q = b"S" * 960, b"_" * 960


def feed(seg, pattern):
    events = []
    for is_speech in pattern:
        ev = seg.push(S if is_speech else Q, is_speech)
        if ev:
            events.append(ev)
    return events


def test_segmenter_early_then_final():
    seg = Segmenter(early_silence_ms=240, end_silence_ms=500)
    events = feed(seg, [False] * 10 + [True] * 30 + [False] * 20)
    kinds = [k for k, _ in events]
    assert kinds == ["tentative", "final"]
    # The early transcript's audio is exactly what the final one would be.
    assert events[0][1] == events[1][1]
    assert events[1][1].count(b"S") == 30 * 960


def test_segmenter_resume_cancels_early():
    seg = Segmenter(early_silence_ms=240, end_silence_ms=500)
    events = feed(seg, [True] * 20 + [False] * 9 + [True] * 20 + [False] * 20)
    kinds = [k for k, _ in events]
    assert kinds == ["tentative", "resume", "tentative", "final"]
    assert events[-1][1].count(b"S") == 40 * 960


def test_segmenter_ignores_clicks():
    seg = Segmenter()
    assert feed(seg, [i % 20 == 0 for i in range(100)]) == []
