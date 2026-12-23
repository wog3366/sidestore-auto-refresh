#!/bin/bash
# run.sh <SideStore> official|patched <folder for the results>
# Runs the app from build.sh on a simulator, and its shortcut action "Refresh All Apps" in the two
# situations of ../run.sh. Ends like ../run.sh: the patched version has to reach the device every time,
# the official one must not. Then it looks at what the user gets to see: the patched version has to stay
# silent when all went well, and only then.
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
    outcome=$(sed -n -E "s/^$number \| ([0-9.]+ s \| )/\1/p" "$documents/auto-refresh.txt")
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
  echo "| $version | $1 | $2 | ${3%% |*} | ${text:0:160} |" | tee -a "$results/results.md"
}

# shows <the refresh> <more arguments>: what Shortcuts shows of the answer (the text of a dialog, or an error),
# and the notifications of SideStore
shows() {
  local refresh=$1 shown=""
  shift
  first_refresh "$@"
  for _ in $(seq 50); do
    shown=$(sed -n "s/^$number | shown | //p" "$documents/auto-refresh.txt")
    if [ -n "$shown" ]; then break; fi
    sleep 0.1
  done
  outcome=$(sed -E -e 's/^result: .*key: "([^"]*)".*/\1/' -e 's/^result: .*/nothing/' <<< "${outcome#* | }")
  echo "| $version | $refresh | ${outcome:0:160} | ${shown:0:160} |" | tee -a "$results/results.md"
  sudo "$tests/vpn.sh" down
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

echo -e "\n| Version | The refresh | Shortcuts shows | SideStore shows |\n|---|---|---|---|" >> "$results/results.md"
shows "went well" -pretendWiFi YES -pretendRefreshed YES
shows "went well after 27 s" -pretendWiFi YES -pretendRefreshed YES -notify YES
shows "failed after 27 s" -pretendWiFi YES -notify YES
shows "had no Wi-Fi"

xcrun simctl launch --terminate-running-process "$device" $id -showSettings YES > /dev/null
sleep 10
xcrun simctl io "$device" screenshot "$results/$version-settings.png" > /dev/null 2>&1 || true
cat "$results/results.md" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

expect() { # expect <how many> <lines like this>
  if [ "$(grep -c "$2" "$results/results.md" || true)" != "$1" ]; then echo "Expected $1: $2"; exit 1; fi
}
case $version in
  patched)
    expect 8 "| reached the device"
    expect 2 "| went well.* | nothing | nothing |"
    expect 1 "| failed after 27 s | error: .*pairing file.* | Failed to Refresh Apps: .*pairing file"
    expect 1 "| had no Wi-Fi | nothing | There is no Wi-Fi, so no apps were refreshed. |" ;;
  official)
    expect 0 "just launched | empty .*| reached the device"
    expect 0 "woken up .*| reached the device"
    expect 1 "| went well | All apps have been refreshed. | nothing |"
    expect 1 "| went well after 27 s | All apps have been refreshed. | Refreshed Apps: All apps have been refreshed. |" ;;
esac
