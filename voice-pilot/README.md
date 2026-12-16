# Voice Pilot

Talk to your Mac and it does the work, powered by **your own Claude** (your Claude plan, your connected apps, your skills). It works like OpenAI's Skydive, built on Claude.

- **Click ✈︎ in the menu bar (or press ⌥Space)** to turn it on. Then just talk: it listens the whole time.
- **It sees and controls the Mac.** It clicks, types, uses shortcuts, opens apps and sites, and runs AppleScript.
- **It uses your connected apps** (Gmail, Outlook, HubSpot, ZoomInfo…) directly when it can. That's much faster than clicking through screens.
- **It does several steps per call.** Claude sends a batch ("click the field, type, press Tab, type") and it all runs at once, checking the screen after each step.
- **It sends the screen with each command.** A screenshot and the list of buttons are captured while you're still talking, so Claude doesn't spend a step looking.
- **Common commands are instant.** "Scroll down", "a little more", "next tab", "go back", "zoom in", "undo" and similar run on your Mac without asking Claude at all.
- **It can show instead of do.** "Where's the share button?" draws an arrow on your screen instead of clicking.
- **You can interrupt it.** Say "wait, use the last two months instead" while it works and it adjusts without starting over.
- **You stay in charge.** Say "stop", press **Esc twice**, or **move the mouse** to take over. It asks "yes or no?" before anything that sends, deletes, pays, posts or changes files.
- **It shows what it's doing.** A pill at the top of the screen shows its status, and an orange ring marks every click.
- **Listening is free and private.** Speech is turned into text on your Mac, and the audio never leaves it. Only what you said, as text, goes to Claude.

## Setup (about 10 minutes, once)

You need a Mac with Apple Silicon (M1 or newer), macOS 14+, and a Claude Pro or Max plan.

```bash
# 1. Claude Code, signed in with your Claude account (skip if you already use it)
curl -fsSL https://claude.ai/install.sh | bash
claude            # type /login, sign in, then /exit

# 2. Voice Pilot
cd voice-pilot
./setup.sh

# 3. Check everything (macOS will ask for permissions; say yes)
./run.sh doctor
```

`doctor` will ask macOS to give **your terminal app** three permissions: **Microphone**, **Accessibility** and **Screen Recording**. Turn them on in System Settings → Privacy & Security, quit and reopen the terminal, then run `./run.sh doctor` again until everything shows ✅. The first run downloads the speech model (about 1.5 GB).

## Use it

```bash
./run.sh          # menu-bar app; click ✈︎ → Start listening, or press ⌥Space
./run.sh type     # type commands instead of talking (good for a first test)
```

Things to try:
- "Open Slack", "scroll down", "next tab", "a little more". These happen instantly, without Claude.
- "Show me where the export button is."
- "What's on my calendar tomorrow?"
- "Find the last email from Dana and draft a reply saying Thursday works."
- "In this spreadsheet, annualize the last three months of income and put it in column H."
- "Wait, use the last two months instead." (while it's working)
- "Stop" / "Stop listening"

## Menu-bar options

| Option | What it does |
|---|---|
| Only when I say "Pilot" | It ignores everything that doesn't start with "Pilot, …" (follow-ups within 12 seconds don't need the name). Turn this on in noisy rooms or during calls. |
| Brain | **Fast** (Haiku), **Balanced** (Sonnet, the default) or **Smart** (Opus, best for hard multi-step tasks). |
| Cursor speed | **Fast** jumps the mouse instantly. **Balanced** and **Deliberate** glide it so you can follow along. |
| Edit my rules… | Standing instructions, like "Draft emails but never send them unless I say send it." Use **Reload rules** after editing. |
| Approve / Deny | Answer a "yes or no?" question without talking. |

## How it works

```
mic → voice detection → Whisper on your Mac → quick local check ─┬─ "stop", "yes/no", "open Slack": handled instantly
                                                                 └─ everything else → Claude (your Claude Code login)
                                                                                         │
            connected apps (Gmail, Outlook, HubSpot…)  ←───────────────────────────────────┤ fastest
            AppleScript, shortcuts, open app/URL  ←────────────────────────────────────────┤
            read the app's buttons and fields as text, then click by id  ←─────────────────┤
            screenshot, then click (x, y)  ←───────────────────────────────────────────────┘ slowest, used last
```

Each action passes a safety check right before it runs. The check uses the text of the dialog a button is in (so "OK" under "Delete this file?" counts as a delete) and treats Return in a form field as a submit. After you say "yes" it checks the target again, and if the screen changed while you answered, it does nothing. After each click it waits for the screen to change; if nothing happened, it tells Claude not to repeat it. Looking and navigating run right away. Sending, deleting, paying, posting, risky shell commands and file changes wait for your "yes".

| File | Job |
|---|---|
| `pilot/ears.py` | Always-on mic, voice detection, Whisper |
| `pilot/router.py` | Instant local decisions (stop, yes/no, ignore noise, open app) |
| `pilot/brain.py` | Long-lived Claude Code session, streaming status, approvals |
| `pilot/tools.py`, `pilot/hands.py` | Mac control: screenshot, read UI as text, click, type, keys, AppleScript |
| `pilot/safety.py` | Rules for what needs a "yes" |
| `pilot/screen.py` | Fast screen capture (ScreenCaptureKit) and change detection |
| `pilot/overlay.py` | Status pill, click ring, approval highlight, point_at arrows |
| `pilot/app.py` | Menu-bar app, hotkeys, Esc×2, mouse takeover |

Settings live in `~/.voice-pilot/` (`settings.json`, `rules.md`, `pilot.log`).

## Honest limits (v0.1)

- **Credits:** several techniques are adapted from the open-source Skydive clones [Freefall](https://github.com/walidboulanouar/freefall) and [Opensky](https://github.com/saadkamal/opensky) (both MIT). See `NOTICE.md`.
- **Screen-only tasks are slower than Skydive.** Skydive streams live video to a model built for it. Claude works from screenshots, so in apps with no connector and no readable layout, each step takes a few seconds. Apps that can be read as text, connected apps and AppleScript are fast.
- **Talking to it vs. talking near it** is decided by Claude reading the transcript (it replies IGNORE to background talk) plus local filters. In noisy places or on calls, turn on **Only when I say "Pilot"**. Recognizing your voice specifically is planned.
- **It works on the main display only.**
- **It hears itself.** Speech that starts while Pilot is talking is dropped (except "stop"). Headphones help.
- **Usage counts against your Claude plan.** Listening costs nothing; only commands do.
