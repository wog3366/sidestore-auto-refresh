#!/bin/bash
# vpn.sh up <WireGuard settings> | down | pause | resume
# Connects and disconnects the tunnel like the WireGuard app. While it is paused, everything sent through it
# has to wait. Needs root.
set -euo pipefail
PATH=/opt/homebrew/bin:$PATH
name_file=/var/run/sidestore-auto-refresh.name

case $1 in
  up)
    rm -f $name_file
    WG_TUN_NAME_FILE=$name_file wireguard-go utun > /dev/null
    name=$(cat $name_file)
    # wg does not know "Address"; the interface gets it below
    grep -v '^Address' "$2" | wg setconf "$name" /dev/stdin
    ifconfig "$name" inet 10.7.0.10/24 10.7.0.10 alias
    ifconfig "$name" mtu 1280 up
    route -q -n add -inet 10.7.0.1/32 -interface "$name" > /dev/null
    ;;
  down)
    # wireguard-go ends, and its interface with it, when its control socket is gone
    if [ -f $name_file ]; then
      rm -f "/var/run/wireguard/$(cat $name_file).sock" $name_file
    fi
    ;;
  pause) pkill -STOP -x wireguard-go ;;
  resume) pkill -CONT -x wireguard-go ;;
esac
