#!/bin/sh
# Publishes a new version of Veil and points the permanent link at it:
#   builds for StaticDelivr, pushes the build with a tag, waits until the CDN serves it, then records it on
#   the Pi (/wisp/latest), which the permanent link and open copies of Shroud read.
# usage: sh tools/release.sh v0.17
set -e
TAG=${1:?usage: release.sh vX.Y}
PI=${PI_HOST:-homelab.local}
REPO=${REPO:-neutro74/veil}
WISP=${WISP:-wss://homelab.tail40e4e3.ts.net/wisp/}
WAX_ORIGIN=${WAX_ORIGIN:-https://homelab.tail40e4e3.ts.net:8443}
cd "$(dirname "$0")/.."
node tools/deploy-cdn.mjs --repo "$REPO" --wisp "$WISP" --host "$WAX_ORIGIN" --tag "$TAG" >/dev/null
(cd build/cdn && git push -q origin cdn && git push -q -f origin "$TAG")
URL="https://cdn.staticdelivr.com/gh/$REPO/$TAG/index.html"
for i in $(seq 1 40); do
  [ "$(curl -s -o /dev/null -w '%{http_code}' "$URL")" = 200 ] && break
  sleep 3
done
# What changed since the last release (commit subjects since the commit it was made from), for the Discord bot's
# release notes in #updates.
PREV=$(curl -s "https://${WISP#wss://}latest" 2>/dev/null | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("commit",""))
except Exception: print("")' 2>/dev/null)
HEAD=$(git rev-parse HEAD)
JSON=$(PREV="$PREV" python3 - "$TAG" "$URL" "$HEAD" <<'PY'
import json, os, subprocess, sys, time
tag, url, head = sys.argv[1:4]
prev = os.environ.get('PREV', '')
span = f'{prev}..{head}' if prev and subprocess.run(['git', 'cat-file', '-e', prev], capture_output=True).returncode == 0 else '-1'
log = subprocess.run(['git', 'log', '--no-merges', '--pretty=%s', *(['-1', head] if span == '-1' else [span])], capture_output=True, text=True).stdout
notes = [l.strip() for l in log.splitlines() if l.strip()][:15]
print(json.dumps({'version': tag, 'url': url, 'at': int(time.time() * 1000), 'commit': head, 'notes': notes}))
PY
)
printf '%s' "$JSON" | ssh "$PI" "sudo tee /var/lib/shroud/data/latest.json >/dev/null && sudo chown shroud:shroud /var/lib/shroud/data/latest.json && sudo chmod 600 /var/lib/shroud/data/latest.json"
echo "released $TAG: $URL"
