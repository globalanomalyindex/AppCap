#!/bin/sh
# PROTOTYPE: build the throwaway delivery harness and start it.
#   ./run.sh         build (the app bundle only once) and start
#   ./run.sh stop    stop it
set -e
cd "$(dirname "$0")"
# Built on the internal disk: an app that reads a removable volume needs one more permission.
B="$HOME/Library/Caches/appcap-delivery-prototype"
APP="$B/AppCapProto.app"
mkdir -p "$B/run"
if [ "$1" = stop ]; then echo quit > "$B/run/cmd"; exit 0; fi

swiftc -O -o "$B/harness" harness.swift

if [ ! -d "$APP" ]; then
  mkdir -p "$APP/Contents/MacOS"
  clang -O -o "$APP/Contents/MacOS/AppCapProto" launcher.c
  cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>dev.appcap.prototype.delivery</string>
  <key>CFBundleName</key><string>AppCapProto</string>
  <key>CFBundleExecutable</key><string>AppCapProto</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF
  codesign --force -s - "$APP"
fi

rm -f "$B/run/cmd"
# Terminal inherits this environment when the harness starts it, so keep it plain.
env -i HOME="$HOME" USER="$USER" LOGNAME="$USER" SHELL="$SHELL" TMPDIR="$TMPDIR" LANG="${LANG:-en_US.UTF-8}" PATH=/usr/bin:/bin:/usr/sbin:/sbin open "$APP"
echo "started; log: $B/run/results.log"
