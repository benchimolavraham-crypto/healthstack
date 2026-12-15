#!/bin/bash
# One-time setup for Voice Pilot. Run from Terminal:  ./setup.sh
set -euo pipefail
cd "$(dirname "$0")"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "Voice Pilot runs on macOS only."; exit 1
fi

PY=""
for c in python3.13 python3.12 python3.11 python3.10 python3; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3,10) else 1)'; then
    PY="$c"; break
  fi
done
if [[ -z "$PY" ]]; then
  echo "Need Python 3.10 or newer. Install it with:  brew install python@3.12"; exit 1
fi
echo "Using $($PY --version)"

$PY -m venv .venv
.venv/bin/pip install --quiet --upgrade pip
echo "Installing packages (a few minutes the first time)…"
.venv/bin/pip install --quiet -r requirements.txt

if ! command -v claude >/dev/null 2>&1; then
  echo
  echo "Claude Code isn't installed. Install it and sign in once:"
  echo "  curl -fsSL https://claude.ai/install.sh | bash"
  echo "  claude        # then type /login and sign in with your Claude account"
fi

echo
echo "Now run the check (it will ask for Mac permissions):"
echo "  ./run.sh doctor"
