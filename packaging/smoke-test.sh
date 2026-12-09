#!/bin/sh
# Check an installed clipboard-history on a virtual X server: it records a
# text and an image copy, saves them owner-only, reloads them after a
# restart, opens the popup, and stops cleanly with --quit.
# Needs: xvfb-run (xvfb, xauth) and dbus-run-session (dbus).
set -eu

if [ "${1:-}" != --inner ]; then
    clipboard-history --version
    HOME=$(mktemp -d)
    export HOME
    unset XDG_DATA_HOME XDG_CONFIG_HOME
    exec dbus-run-session -- xvfb-run -a sh "$0" --inner
fi

DIR=$(cd "$(dirname "$0")" && pwd)
PY=/usr/bin/python3

clipboard-history --daemon &
daemon=$!
sleep 2
"$PY" -I "$DIR/smoke-test.py" copy
clipboard-history --quit
wait "$daemon"
"$PY" -I "$DIR/smoke-test.py" check

# Reload after a restart, show the popup, quit again.
clipboard-history --daemon &
daemon=$!
sleep 2
clipboard-history
sleep 1
clipboard-history --quit
wait "$daemon"
"$PY" -I "$DIR/smoke-test.py" check
clipboard-history --quit  # nothing running: must return quietly
