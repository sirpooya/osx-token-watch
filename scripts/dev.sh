#!/bin/bash
# Fast dev loop for the settings window: incremental build, then swap the dev window in place.
# The installed /Applications app is never touched.
#   scripts/dev.sh          build once and show the window
#   scripts/dev.sh --watch  do it again on every saved change
#   scripts/dev.sh --login  the Codex login windows instead (waiting, signed in), nothing signs in
#   scripts/dev.sh --login-page  opens the "signed in" page in the browser, only when working on that page
set -uo pipefail
cd "$(dirname "$0")/.."

DD="$HOME/Library/Developer/Xcode/DerivedData/TokenWatch-dev"
APP="$DD/Build/Products/Debug/TokenWatch.app"
LOG="$DD/dev-build.log"
SIGN=$(scripts/signing.sh)
mkdir -p "$DD"
MODE=1
[ "${1:-}" = "--login" ] && MODE=login
[ "${1:-}" = "--login-page" ] && MODE=login-page

build_and_show() {
  local start=$SECONDS old
  if ! xcodebuild -project TokenWatch.xcodeproj -scheme TokenWatch -configuration Debug \
      -derivedDataPath "$DD" -skipPackageUpdates build \
      CODE_SIGN_IDENTITY="$SIGN" \
      CODE_SIGN_STYLE=Manual PROVISIONING_PROFILE_SPECIFIER="" DEVELOPMENT_TEAM="" \
      >"$LOG" 2>&1; then
    grep -E "error:" "$LOG" | sort -u || tail -20 "$LOG"
    echo "Build failed. Full log: $LOG"
    return 1
  fi
  # Xcode registers every build's widgets with macOS, and only the installed app's should be offered
  pluginkit -r "$APP/Contents/PlugIns/TokenWatchWidget.appex" 2>/dev/null
  # Old window goes only after the new one is up, so there is no gap
  old=$(pgrep -f "$APP/Contents/MacOS/TokenWatch")
  open -n -g --env TOKENWATCH_DEV_SETTINGS=$MODE "$APP" || return 1
  sleep 0.7
  [ -n "$old" ] && kill $old 2>/dev/null
  echo "Dev window updated in $((SECONDS - start))s"
}

fingerprint() {
  find TokenWatch TokenWatchShared TokenWatchWidget Config -type f ! -name .DS_Store -exec stat -f '%m %N' {} + | sort | md5
}

if [ "${1:-}" != "--watch" ]; then
  build_and_show
  exit
fi

last=""
while true; do
  now=$(fingerprint)
  if [ "$now" != "$last" ]; then
    last=$now
    build_and_show
  fi
  sleep 1
done
