#!/bin/bash
# run.sh <SideStore> official|patched <folder for the results>
# Runs the app from build.sh on a simulator, and its shortcut action "Refresh All Apps" in the two
# situations of ../run.sh and once without Wi-Fi. Ends like ../run.sh: the patched version has to reach
# the device every time, the official one must not.
set -euo pipefail
tests=$(cd "$(dirname "$0")/.." && pwd)
sources=$(cd "$1" && pwd) version=$2
app=$sources/build/simulator/Build/Products/Release-iphonesimulator/SideStore.app conf=$sources/SideStore.conf
mkdir -p "$3"; results=$(cd "$3" && pwd)
id=com.SideStore.SideStore port=47152
# The app copies its log to the system log. The official em_proxy fills that with complaints about its dead
# socket, without a pause, until the whole simulator crawls
export SIMCTL_CHILD_OS_ACTIVITY_MODE=disable
clang -o "$tests/killsock" "$tests/killsock.c"

device=$(xcrun simctl list devices | sed -n 's/^ *SideStore (\([0-9A-F-]*\)).*/\1/p' | head -1)
xcrun simctl bootstatus "$device" -b | tail -1
xcrun simctl install "$device" "$app"
documents=$(xcrun simctl get_app_container "$device" $id data)/Documents
mkdir -p "$documents"
swift "$tests/app/pairing.swift" > "$documents/ALTPairingFile.mobiledevicepairing"
: > "$documents/auto-refresh.txt"

python3 "$tests/device.py" $port &
stand_in=$!
finish() {
  kill $stand_in
  sudo "$tests/vpn.sh" down
  # The official em_proxy complains about a dead socket without a pause
  for log in "$documents"/ConsoleLogs/*.log; do
    LC_ALL=C grep -a -v -e "set UDP timeout" -e "^Rebinding to socket" "$log" | head -c 5000000 > "$results/$(basename "$log")" || true
  done
  cp "$documents/auto-refresh.txt" "$results/" || true
}
trap finish EXIT

# Waits for the answer to refresh number "number", and sets "outcome". The action itself gives up after 27 seconds
number=0
answer() {
  for _ in $(seq 350); do
    outcome=$(sed -n "s/^$number | //p" "$documents/auto-refresh.txt")
    if [ -n "$outcome" ]; then return; fi
    sleep 0.1
  done
  outcome="35 s | no answer"
}

refresh() {
  number=$((number + 1))
  echo $number > "$documents/refresh.new"
  mv "$documents/refresh.new" "$documents/refresh"
  answer
}

# first_refresh <more arguments>: the shortcut while SideStore is closed. Sets "pid" and "outcome"
first_refresh() {
  xcrun simctl terminate "$device" $id 2> /dev/null || true
  sudo "$tests/vpn.sh" up "$conf"
  sleep 3
  number=$((number + 1))
  pid=$(xcrun simctl launch "$device" $id -enableEMPforWireguard YES -remotePairingPortOverride $port \
    -refreshAtLaunch $number "$@" | sed "s/.*: //")
  answer
}

# The stand-in is no iPhone: once the app has reached it, the refresh ends with an error about the pairing file
reached() { grep -q -i "pairing file" <<< "$1"; }

report() { # report <SideStore was> <Device IP> <time | result>
  local text=${3#* | }
  if reached "$3"; then text="reached the device"; fi
  text=$(sed -E "s/^result: .*key: \"([^\"]*)\".*/answer: \1/" <<< "$text" | cut -c1-160)
  echo "| $version | $1 | $2 | ${3%% |*} | $text |" | tee -a "$results/results.md"
}

round() { # round <Device IP>
  local arguments=(-pretendWiFi YES)
  if [ -n "$1" ]; then arguments+=(-TunnelOverridePeerIp "$1"); fi

  first_refresh "${arguments[@]}"
  report "just launched" "${1:-empty}" "$outcome"

  # By hand, until it works: then SideStore goes to sleep in good order
  for _ in 1 2 3; do
    refresh
    if reached "$outcome"; then break; fi
    sleep 2
  done
  echo "before sleeping: $outcome"
  xcrun simctl io "$device" screenshot "$results/$version-${1:-empty}.png" > /dev/null 2>&1 || true
  sudo "$tests/sleep.sh" "$pid" "$conf"
  refresh
  report "woken up" "${1:-empty}" "$outcome"
  kill -KILL "$pid" 2> /dev/null || true   # at once, for the same reason
  sudo "$tests/vpn.sh" down
}

echo "| Version | SideStore was | Device IP | Time | Result |" > "$results/results.md"
echo "|---|---|---|---|---|" >> "$results/results.md"
round ""; round ""; round ""; round 10.7.0.1

first_refresh
report "just launched, no Wi-Fi" empty "$outcome"

xcrun simctl launch --terminate-running-process "$device" $id -showSettings YES > /dev/null
sleep 10
xcrun simctl io "$device" screenshot "$results/$version-settings.png" > /dev/null 2>&1 || true
cat "$results/results.md" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

count() { grep -c "$1" "$results/results.md" || true; }
case $version in
  patched) [ "$(count "| reached the device")" = 8 ] && [ "$(count "There is no Wi-Fi")" = 1 ] ;;
  official) [ "$(count "just launched | empty .*| reached the device")" = 0 ] && [ "$(count "woken up .*| reached the device")" = 0 ] ;;
esac
