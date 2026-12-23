#!/bin/bash
# sleep.sh <pid> <WireGuard settings>
# Puts a process through a night on the iPhone. Needs root.
set -euo pipefail
cd "$(dirname "$0")"
trap 'kill -CONT "$1"' EXIT

./vpn.sh down      # the last action of the shortcut, the last time it ran
sleep 2
kill -STOP "$1"    # iOS suspends the app ...
./killsock "$1"    # ... and takes its sockets back
sleep 2
./vpn.sh up "$2"
sleep 3            # the shortcut waits 3 seconds, then "Refresh All Apps" wakes the app up
