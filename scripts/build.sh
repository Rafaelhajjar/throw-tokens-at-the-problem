#!/bin/zsh
set -euo pipefail
TASK_SOURCE="${0:A:h:h}"
TASK_OUTPUT="${TASK_SOURCE:h}"
TASK_BUILD="${THROWTOKENS_BUILD_DIR:-${TASK_SOURCE}/.build}"
TASK_APP="${TASK_OUTPUT}/Throw Tokens.app"
swift build --package-path "$TASK_SOURCE" --scratch-path "$TASK_BUILD" -c release
mkdir -p "$TASK_APP/Contents/MacOS" "$TASK_APP/Contents/Resources"
cp "$TASK_BUILD/release/ThrowTokens" "$TASK_APP/Contents/MacOS/ThrowTokens"
cat > "$TASK_APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ThrowTokens</string>
<key>CFBundleIdentifier</key><string>com.rafael.throwtokens</string>
<key>CFBundleName</key><string>Throw Tokens</string>
<key>CFBundleDisplayName</key><string>Throw Tokens at the Problem</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSScreenCaptureUsageDescription</key><string>Capture the small area around the problem you click, for your review before sending it to Codex.</string>
</dict></plist>
PLIST
# Use a configured Apple signing identity when one is available. Ad hoc signatures
# are build-specific; macOS can require a fresh Screen Recording grant after changes.
codesign --force --sign "${THROWTOKENS_SIGNING_IDENTITY:--}" --identifier com.rafael.throwtokens "$TASK_APP"
"$TASK_APP/Contents/MacOS/ThrowTokens" --self-test
print "Built: $TASK_APP"
