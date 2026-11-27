#!/bin/bash
# Starts the SightLines server for this folder, unless it is already running.
# Used by the start files. Prints the server's process number when it starts one.
cd "$(dirname "$0")/../.."
PORT=8765
URL="http://localhost:$PORT/"

# already running: keep it only if it is serving this same folder, with the phone remote
if curl -s -o /dev/null "$URL"; then
  if curl -s "$URL" | cmp -s - index.html && curl -s -o /dev/null -w "%{http_code}" "${URL}api/info" | grep -q 200; then
    exit 0
  fi
  echo "An older SightLines is running. Stopping it and starting this one." >&2
  lsof -ti tcp:$PORT -sTCP:LISTEN | xargs kill 2>/dev/null
  sleep 1
fi

# find something that can serve the folder, without asking to install anything
SERVER=""
for p in /opt/homebrew/bin/python3 /usr/local/bin/python3 /Library/Frameworks/Python.framework/Versions/Current/bin/python3; do
  if [ -x "$p" ]; then SERVER="$p lib/server/serve.py $PORT"; break; fi
done
if [ -z "$SERVER" ] && xcode-select -p >/dev/null 2>&1 && [ -x /usr/bin/python3 ]; then
  SERVER="/usr/bin/python3 lib/server/serve.py $PORT"
fi
if [ -z "$SERVER" ] && [ -x /usr/bin/ruby ]; then
  SERVER="/usr/bin/ruby lib/server/serve.rb $PORT"
fi
if [ -z "$SERVER" ]; then
  echo "Could not find Python or Ruby on this Mac to run SightLines." >&2
  exit 1
fi

nohup $SERVER >/dev/null 2>&1 &
echo $!
for i in $(seq 1 60); do
  curl -s -o /dev/null "$URL" && exit 0
  sleep 0.25
done
echo "The SightLines server did not start." >&2
exit 1
