#!/bin/sh
# Installs SteamCMD (if needed) and one dedicated-server app. This does not run a server and does not
# touch a remote host unless you run it there. Usage:
#   tools/steamcmd.sh <appid> [install-dir]
# Examples:
#   tools/steamcmd.sh 232370              # HL2DM dedicated server
#   tools/steamcmd.sh 232330 /srv/css     # CS:S dedicated server
set -eu
APP=${1:?usage: steamcmd.sh <appid> [install-dir]}
DIR=${2:-$HOME/steam/$APP}
ROOT=${STEAMCMD_DIR:-$HOME/steamcmd}
TARBALL=steamcmd_linux.tar.gz
URL=https://steamcdn-a.akamaihd.net/client/installer/$TARBALL

mkdir -p "$ROOT" "$DIR"
if [ ! -x "$ROOT/steamcmd.sh" ]; then
  echo "steamcmd: downloading SteamCMD into $ROOT"
  (cd "$ROOT" && curl -fsSL "$URL" -o "$TARBALL" && tar -xzf "$TARBALL" && rm -f "$TARBALL")
fi

echo "steamcmd: installing app $APP into $DIR"
"$ROOT/steamcmd.sh" +force_install_dir "$DIR" +login anonymous +app_update "$APP" validate +quit

echo
echo "steamcmd: $APP installed in $DIR"
echo "HL2DM: $DIR/srcds_run -game hl2mp +map dm_lockdown +maxplayers 16"
echo "CS:S:  $DIR/srcds_run -game cstrike +map de_dust2 +maxplayers 16"
echo
echo "The browser Source client still needs a WebSocket/UDP transport; see SOURCE.md."
