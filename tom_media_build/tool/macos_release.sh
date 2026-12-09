#!/usr/bin/env bash
# Signs the demo's macOS release build with the team's Developer ID
# Application identity and the hardened runtime, notarises and staples it,
# and zips it for download.
#
#   tool/macos_release.sh <app> <entitlements> <zip>
#
# MEDIA_TEAM_ID                  the Apple team (default 76GL2352WM)
# MEDIA_MACOS_SIGNING_IDENTITY   the identity by its keychain name, instead of
#                                the team's Developer ID Application identity
# MEDIA_NOTARY_PROFILE           the notarytool keychain profile (default
#                                tsm-notary, the team's)
#
# Without the identity the app is signed ad hoc and not notarised, with a
# warning: it runs on this Mac, and elsewhere only after a right-click Open.
set -euo pipefail

app="$1"
entitlements="$2"
zip="$3"
team="${MEDIA_TEAM_ID:-76GL2352WM}"
profile="${MEDIA_NOTARY_PROFILE:-tsm-notary}"
identity="${MEDIA_MACOS_SIGNING_IDENTITY:-}"
if [ -z "$identity" ]; then
  identity="$(security find-identity -v -p codesigning |
    sed -n "s/.*\"\(Developer ID Application: .* ($team)\)\"$/\1/p" | head -1)"
fi
timestamp=(--timestamp)
if [ -z "$identity" ]; then
  echo "warning: no Developer ID Application identity of team $team in the keychain: signed ad hoc, not notarised" >&2
  identity="-"
  timestamp=(--timestamp=none)
fi
echo "signing with: $identity"

sign() {
  codesign --force "${timestamp[@]}" --options runtime --sign "$identity" "$@"
}

# Inside out: every Mach-O file in the bundle but the main executable, then
# every nested bundle (deepest first), then the application with its
# entitlements.
main="$app/Contents/MacOS/$(defaults read "$app/Contents/Info.plist" CFBundleExecutable)"
while IFS= read -r -d '' f; do
  [ "$f" = "$main" ] && continue
  if file -b "$f" | grep -q 'Mach-O'; then sign "$f"; fi
done < <(find "$app/Contents" -type f -print0)
while IFS= read -r -d '' b; do
  sign "$b"
done < <(find "$app/Contents" -depth -type d \( -name '*.framework' -o -name '*.bundle' -o -name '*.xpc' -o -name '*.app' \) -print0)
sign --entitlements "$entitlements" "$app"
codesign --verify --deep --strict --verbose=2 "$app"

if [ "$identity" != "-" ]; then
  upload="$zip.upload.zip"
  rm -f "$upload"
  ditto -c -k --keepParent "$app" "$upload"
  echo "notarising with profile $profile (this waits for Apple)"
  result="$(xcrun notarytool submit "$upload" --keychain-profile "$profile" --wait --output-format json)"
  rm -f "$upload"
  echo "$result"
  status="$(printf '%s' "$result" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("status",""))')"
  if [ "$status" != "Accepted" ]; then
    id="$(printf '%s' "$result" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))')"
    [ -n "$id" ] && xcrun notarytool log "$id" --keychain-profile "$profile" || true
    echo "notarisation: $status" >&2
    exit 1
  fi
  xcrun stapler staple "$app"
  spctl --assess --type execute --verbose=2 "$app"
fi

rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "written: $zip"
