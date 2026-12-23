#!/bin/bash
# compare.sh <official IPA> <new IPA>
# Shows everything but the compiled code that differs between the two: files, settings (Info.plist),
# permissions (entitlements) and linked libraries. Fails if the new one lacks the patches, or could still
# tell the user that a refresh went well. Needs ldid.
set -euo pipefail
work=$(mktemp -d)

describe() {
  mkdir "$2"
  unzip -q "$1" -d "$2"
  (
    cd "$2"
    find . -type f | LC_ALL=C sort | while IFS= read -r file; do
      if file -b "$file" | grep -q Mach-O; then
        echo "== $file (code)"
        ldid -e "$file"
        otool -L "$file" | tail -n +2
        vtool -show-build "$file" | grep -E 'platform|minos|sdk'
      elif [ "$(basename "$file")" = Info.plist ]; then
        echo "== $file"
        plutil -convert xml1 -o - "$file"
      elif [[ $file != *_CodeSignature/* ]]; then
        echo "== $file $(shasum -a 256 < "$file" | cut -c 1-16)"
      fi
    done
  ) > "$2.txt"
}

describe "$1" "$work/official"
describe "$2" "$work/new"
echo "$(grep -c '^==' "$work/official.txt") files in the official IPA, $(grep -c '^==' "$work/new.txt") in the new one"
diff -U 3 "$work/official.txt" "$work/new.txt" || true

for text in 'Version %@%@ + fix 2' 'There is no Wi-Fi, so no apps were refreshed' 'the device did not answer within' 'EMP socket rebind error'; do
  grep -rFaq "$text" "$work/new" || { echo "Not in the new IPA: $text"; exit 1; }
done
text='All apps have been refreshed'
grep -rFaq "$text" "$work/official" || { echo "Not in the official IPA: $text"; exit 1; }
if grep -rFal "$text" "$work/new"; then echo "Still in the new IPA: $text"; exit 1; fi
echo "The patches are in the new IPA, and nothing in it says that all went well."
