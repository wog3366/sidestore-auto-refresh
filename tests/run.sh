#!/bin/bash
# run.sh <folder made by fetch.sh> official|patched
# Runs AutoRefreshTests.swift against minimuxer, 3 times with "Device IP" empty and 3 times filled in.
# The patched version has to reach the device every time; the official one must not, or the tests prove
# nothing. Needs macOS, wireguard-go, wireguard-tools, and sudo without a password.
set -euo pipefail
tests=$(cd "$(dirname "$0")" && pwd)
sources=$(cd "$1" && pwd)
version=$2
minimuxer=$sources/SideStore/Dependencies/minimuxer
log=$sources/auto-refresh-$version.log

export TESTS_FOLDER=$tests DEVICE_PORT=47152 WIREGUARD_CONF=$sources/SideStore/SideStore.conf

# The official em_proxy complains about a dead socket without a pause
without_flood() {
  grep --line-buffered -v -e 'set UDP timeout.*}$' -e '^Rebinding to socket$'
}

run_test() {
  echo "::group::$version, $1, Device IP '$DEVICE_IP'"
  xcrun xctest -XCTest "MinimuxerTests.AutoRefreshTests/$1" \
    "$sources/build/Build/Products/Debug/MinimuxerTests.xctest" 2>&1 | without_flood | tee -a "$log" || true
  echo "::endgroup::"
}

clang -o "$tests/killsock" "$tests/killsock.c"
cp "$tests/AutoRefreshTests.swift" "$minimuxer/Tests/"
# idevice and libimobiledevice define the same functions. They link only when dead code is stripped, as in the app
(cd "$minimuxer" && xcodebuild build-for-testing -quiet -scheme Minimuxer \
  -destination platform=macOS,arch=arm64 -derivedDataPath "$sources/build" \
  DEAD_CODE_STRIPPING=YES OTHER_SWIFT_FLAGS="\$(inherited)$([ "$version" = patched ] && echo ' -DPATCHED')")

python3 "$tests/device.py" $DEVICE_PORT &
device=$!
trap 'kill $device; sudo "$tests/vpn.sh" down' EXIT

: > "$log"
for DEVICE_IP in "" 10.7.0.1; do
  export DEVICE_IP
  for _ in 1 2 3; do
    sudo "$tests/vpn.sh" up "$WIREGUARD_CONF"
    sleep 3
    run_test testJustLaunched
    sudo "$tests/vpn.sh" down
    run_test testWokenUp
    sudo "$tests/vpn.sh" down
    run_test testBusyMoment
    sudo "$tests/vpn.sh" down
  done
done

results=$(grep -o 'AUTO-REFRESH |.*' "$log" | sed 's/^AUTO-REFRESH //')
{
  echo "| Version | SideStore was | Device IP | Time | Result |"
  echo "|---|---|---|---|---|"
  echo "$results"
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

count() { grep -c "$1" <<< "$results" || true; }
case $version in
  patched) [ "$(count '| reached the device')" = 18 ] ;;
  official) [ "$(count 'just launched | empty .* did not reach')" = 3 ] && [ "$(count 'woken up .* did not reach')" = 6 ] &&
    [ "$(count 'busy for a moment .* did not reach')" = 6 ] ;;
esac
