#!/bin/bash
# Start Voice Pilot.   ./run.sh          menu-bar app
#                      ./run.sh doctor   check setup
#                      ./run.sh type     type commands instead of talking
cd "$(dirname "$0")"
exec .venv/bin/python -m pilot "$@"
