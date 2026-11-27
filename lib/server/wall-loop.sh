#!/bin/bash
# Keeps the SightLines wall open full screen, in Safari or Chrome (see WALL-BROWSER.txt).
# If the browser is closed or crashes, it opens again a few seconds later.
# Stopped by "Stop SightLines (Mac).command", or by "stop wall" on the phone.
cd "$(dirname "$0")/../.."
URL="http://localhost:8765/"
FLAG="lib/server/.wall-stopped"
PIDFILE="lib/server/.wall-loop.pid"
BROWSER=$(grep -v '^#' WALL-BROWSER.txt 2>/dev/null | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]' | head -c 10)
[ -z "$BROWSER" ] && BROWSER=safari

# only one keeper at a time
if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then exit 0; fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

if [ "$BROWSER" = "chrome" ]; then
  # its own Chrome profile, kept apart from everyday Chrome
  PROFILE="$HOME/Library/Application Support/SightLines Wall"
  CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  [ -x "$CHROME" ] || CHROME="$HOME/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  if [ ! -x "$CHROME" ]; then echo "Google Chrome is not installed in Applications." >&2; exit 1; fi
  mkdir -p "$PROFILE"
  while [ ! -f "$FLAG" ]; do
    # after a power cut Chrome offers to restore the last pages; tell it the last close was a clean one
    sed -i '' -e 's/"exited_cleanly":false/"exited_cleanly":true/' -e 's/"exit_type":"Crashed"/"exit_type":"Normal"/' \
      "$PROFILE/Default/Preferences" 2>/dev/null
    "$CHROME" --user-data-dir="$PROFILE" --kiosk --no-first-run --no-default-browser-check \
      --use-fake-ui-for-media-stream --autoplay-policy=no-user-gesture-required \
      --disable-session-crashed-bubble --noerrdialogs --disable-features=Translate,TranslateUI \
      --overscroll-history-navigation=0 --disable-pinch --hide-crash-restore-bubble \
      "$URL" >/dev/null 2>&1
    [ -f "$FLAG" ] && break
    sleep 3
  done
  exit 0
fi

# Safari: open the wall in one window, full screen. Safari has no kiosk mode, so full screen is set
# through System Events, which needs Terminal to be allowed under Privacy & Security > Accessibility.
show_wall() {
  osascript >/dev/null 2>&1 <<OSA
tell application "Safari"
  activate
  if (count of windows) is 0 then make new document
  set URL of front document to "$URL"
  -- one window only: close any others Safari reopened from last time
  repeat while (count of windows) > 1
    close window 2
  end repeat
end tell
delay 2
tell application "System Events" to tell process "Safari"
  set frontmost to true
  try
    if value of attribute "AXFullScreen" of window 1 is false then set value of attribute "AXFullScreen" of window 1 to true
  end try
end tell
OSA
}

while [ ! -f "$FLAG" ]; do
  if ! pgrep -x Safari >/dev/null; then
    open -a Safari "$URL"
    sleep 5
    show_wall
  else
    # Safari is open: make sure the wall window is still there and on SightLines
    WINS=$(osascript -e 'tell application "Safari" to count windows' 2>/dev/null || echo 1)
    PAGE=$(osascript -e 'tell application "Safari" to get URL of front document' 2>/dev/null || echo "$URL")
    case "$PAGE" in "$URL"*) ;; *) show_wall ;; esac
    [ "$WINS" = "0" ] && show_wall
  fi
  sleep 5
done
