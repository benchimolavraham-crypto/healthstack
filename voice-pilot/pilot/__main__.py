"""Entry point.

    python -m pilot           start the menu-bar app
    python -m pilot doctor    check permissions, microphone, speech model and Claude login
    python -m pilot type      control the Mac by typing instead of talking (for testing)
"""

from __future__ import annotations

import asyncio
import logging
import platform
import sys

from .config import LOG_FILE, Settings


def _logging(to_console: bool) -> None:
    LOG_FILE.parent.mkdir(parents=True, exist_ok=True)
    handlers: list[logging.Handler] = [logging.FileHandler(LOG_FILE)]
    if to_console:
        handlers.append(logging.StreamHandler(sys.stderr))
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s", handlers=handlers)


def doctor() -> int:
    ok = True

    def line(good: bool, what: str, fix: str = "") -> None:
        nonlocal ok
        ok &= good
        print(("  ✅ " if good else "  ❌ ") + what + ("" if good or not fix else f"\n     → {fix}"))

    print("Voice Pilot check\n")
    line(platform.system() == "Darwin", "macOS", "Voice Pilot only runs on a Mac.")
    line(platform.machine() == "arm64", "Apple Silicon (M1 or later)",
         "Intel Macs work but transcription is slower (uses faster-whisper).")
    line(sys.version_info >= (3, 10), f"Python {platform.python_version()}", "Install Python 3.10 or newer.")

    from .hands import Hands

    perms = Hands.check_permissions(prompt=True)
    fix = "System Settings → Privacy & Security → {} → turn on your terminal app (Terminal, iTerm…), then rerun."
    line(perms["accessibility"], "Accessibility (control mouse and keyboard)", fix.format("Accessibility"))
    line(perms["screen_recording"], "Screen Recording (see the screen)", fix.format("Screen Recording"))

    try:
        import sounddevice as sd

        dev = sd.query_devices(kind="input")
        line(True, f"Microphone: {dev['name']}")
    except Exception as e:
        line(False, "Microphone", f"{e}. Allow Microphone for your terminal in Privacy & Security.")

    settings = Settings.load()
    try:
        from .ears import Transcriber

        print("  …  loading speech model (first time downloads ~1.5 GB)")
        backend = Transcriber(settings).load()
        line(True, f"Speech model ({backend})")
    except Exception as e:
        line(False, "Speech model", str(e)[:200])

    print("  …  connecting to Claude with your Claude Code login")
    connectors = asyncio.run(_check_claude(settings))
    if connectors is None:
        line(False, "Claude login", "Run `claude` in Terminal, sign in with your Claude account, then rerun.")
    else:
        line(True, "Claude login")
        others = [c for c in connectors if c != "mac"]
        print("     Connected apps Claude can use: " + (", ".join(others) if others else "none found"))
    print("\nAll good. Start it with ./run.sh" if ok else "\nFix the ❌ items above, then run this again.")
    return 0 if ok else 1


async def _check_claude(settings: Settings):
    from .brain import Brain
    from .hands import Hands

    class Quiet:
        def status(self, *a, **k): pass
        def speak(self, *a, **k): pass
        def busy_changed(self, *a, **k): pass

    async def no(*_args):
        return False

    brain = Brain(settings, Hands(settings), Quiet(), no)
    try:
        await asyncio.wait_for(brain.start(), 120)
        await asyncio.sleep(2)  # let the init message arrive
        return brain.connectors
    except Exception as e:
        logging.getLogger("pilot").exception("claude check failed")
        print(f"     ({str(e)[:200]})")
        return None
    finally:
        await brain.close()


def type_mode() -> int:
    """Same brain and hands, but you type commands and answer y/n in the terminal."""
    from .brain import Brain
    from .hands import Hands

    settings = Settings.load()

    class Console:
        def status(self, text, state="working"):
            print(f"  · {text}")

        def speak(self, text):
            print(f"\nPilot: {text}\n")

        def busy_changed(self, busy):
            pass

    async def main():
        loop = asyncio.get_running_loop()

        async def confirm(question, point=None):
            answer = await loop.run_in_executor(None, input, f"  ? {question}? [y/N] ")
            return answer.strip().lower() in ("y", "yes")

        brain = Brain(settings, Hands(settings), Console(), confirm)
        await brain.start()
        print("Type a command (Ctrl-C to quit).")
        while True:
            text = await loop.run_in_executor(None, input, "> ")
            if not text.strip():
                continue
            await brain.send(text)
            while brain.busy:
                await asyncio.sleep(0.1)

    try:
        asyncio.run(main())
    except (KeyboardInterrupt, EOFError):
        print()
    return 0


def main() -> int:
    cmd = sys.argv[1] if len(sys.argv) > 1 else "app"
    _logging(to_console=cmd != "app")
    if cmd == "doctor":
        return doctor()
    if cmd == "type":
        return type_mode()
    if cmd == "app":
        from .app import run

        run()
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
