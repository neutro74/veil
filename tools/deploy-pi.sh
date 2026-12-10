#!/bin/sh
# Installs Shroud's Wisp relay on the Pi (default host homelab.local) as the `shroud` systemd service.
# The app itself is static and goes to StaticDelivr (tools/deploy-cdn.mjs).
set -e
HOST=${PI_HOST:-homelab.local}
cd "$(dirname "$0")/.."
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/shroud-stage.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/scripts" "$STAGE/vendor"
cp -r server package.json package-lock.json deploy NOTICE "$STAGE/"
# WaX HTTP tools (decompile/disassemble/info/properties/typecheck). The Rust decompiler
# binary is built on the Pi (arm64) and lives in vendor/luau-decompiler/bin, which the
# remote rsync below protects from --delete; only its source and opmaps are shipped here.
cp -r scripts/wax "$STAGE/scripts/"
cp -r vendor/luau-decompiler "$STAGE/vendor/"
(cd "$STAGE" && npm ci --omit=dev --ignore-scripts --no-audit --no-fund >/dev/null)
rsync -a --delete "$STAGE/" "$HOST:shroud-stage/"
ssh "$HOST" 'set -e
  # Shroud runs on its own Node 22 (for SQLite), leaving the system Node alone.
  if [ ! -x /opt/shroud-node/bin/node ]; then
    V=v22.23.1; F=node-$V-linux-arm64.tar.xz
    cd /tmp && curl -fsSLO https://nodejs.org/dist/$V/$F && curl -fsSL https://nodejs.org/dist/$V/SHASUMS256.txt | grep " $F\$" | sha256sum -c -
    sudo mkdir -p /opt/shroud-node && sudo tar -xJf $F -C /opt/shroud-node --strip-components=1 && rm $F && cd
  fi
  id shroud >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin shroud
  sudo mkdir -p /opt/shroud
  # --exclude=dist keeps the uploaded app/engine tree; the other excludes preserve host-built
  # pieces: the arm64 luau-decompiler and luau-analyze, and the WaX runner toolchain under /wax.
  sudo rsync -a --delete --exclude=dist --exclude=/vendor/luau-decompiler/bin/ --exclude=/vendor/luau --exclude=/wax --exclude=/curtain.json --chown=root:root --chmod=Du=rwx,Dgo=rx,Fu=rw,Fgo=r ~/shroud-stage/ /opt/shroud/
  # Serve the app from this host (the CDN build points engine.json at PUBLIC_URL).
  sudo mkdir -p /etc/systemd/system/shroud.service.d
  printf '[Service]\nEnvironment=STATIC=1\nEnvironment=DIST=/opt/shroud/dist\n' | sudo tee /etc/systemd/system/shroud.service.d/static.conf >/dev/null
  sudo install -m 644 /opt/shroud/deploy/shroud.service /etc/systemd/system/shroud.service
  sudo systemctl daemon-reload
  sudo systemctl enable shroud >/dev/null 2>&1
  sudo systemctl restart shroud
  sleep 2
  systemctl is-active shroud
  curl -sf http://127.0.0.1:8790/health'
echo
echo "deployed to $HOST"
