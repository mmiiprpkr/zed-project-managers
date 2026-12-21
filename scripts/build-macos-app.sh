#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ "$(uname -s)" != "Darwin" ]; then
  echo "The AppKit application requires macOS." >&2
  exit 1
fi
cargo build --release --bin zed-project
app="target/Zed Project Manager.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp target/release/zed-project "$app/Contents/MacOS/zed-project-manager"
cp native/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Zed Project Manager</string>
<key>CFBundleIdentifier</key><string>local.zed-project-manager</string>
<key>CFBundleExecutable</key><string>zed-project-manager</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
echo "Built $app"
