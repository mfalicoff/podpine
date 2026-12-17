#!/usr/bin/env bash
# Builds a signed iOS release and uploads it to TestFlight as an
# internal-only build, so groups set to distribute automatically get it.
#
# Signs with Xcode's signed-in account (automatic signing, team F9TKP8D39S).
#
#   ./scripts/upload_testflight.sh [build-number]
#
# The build number defaults to the time as YYMMDDHHMM: App Store Connect
# needs each upload of a version to be numbered above the last one, and
# build 2612171941 is already uploaded for 1.0.0. Set PODPINE_SENTRY_DSN to
# send crash reports from the build.
set -euo pipefail

cd "$(dirname "$0")/.."

build_number="${1:-$(date +%y%m%d%H%M)}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cat > "$work/ExportOptions.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>F9TKP8D39S</string>
  <key>signingStyle</key><string>automatic</string>
  <key>testFlightInternalTestingOnly</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
EOF

if [[ -z "${PODPINE_SENTRY_DSN:-}" ]]; then
  echo "PODPINE_SENTRY_DSN is not set: this build will not send crash reports." >&2
fi

echo "Building iOS release, build $build_number"
flutter build ipa --release \
  --build-number="$build_number" \
  --dart-define=PODPINE_SENTRY_DSN="${PODPINE_SENTRY_DSN:-}" \
  --dart-define=PODPINE_ENVIRONMENT=production

echo "Uploading build $build_number to TestFlight (internal only)"
xcodebuild -exportArchive \
  -archivePath build/ios/archive/Runner.xcarchive \
  -exportOptionsPlist "$work/ExportOptions.plist" \
  -exportPath "$work/export" \
  -allowProvisioningUpdates
