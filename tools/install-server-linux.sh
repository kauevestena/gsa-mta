#!/usr/bin/env bash
# Install or update a local MTA:SA Linux x64 server with the GSA resource.
# Downloads the official server, base configuration and default resources
# from multitheftauto.com, copies resources/gsa and enables it at startup.
# Existing configuration, accounts and other resources are kept.
# It never starts the server. Usage: tools/install-server-linux.sh [DIR]
set -euo pipefail

DEST="${1:-$HOME/mta-server}"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SERVER_URL="https://linux.multitheftauto.com/dl/multitheftauto_linux_x64.tar.gz"
CONFIG_URL="https://linux.multitheftauto.com/dl/baseconfig.tar.gz"
RESOURCES_URL="https://mirror-cdn.multitheftauto.com/mtasa/resources/mtasa-resources-latest.zip"

for tool in curl tar unzip; do
    command -v "$tool" >/dev/null || { echo "Missing '$tool'. On Debian/Ubuntu: sudo apt install curl tar unzip" >&2; exit 1; }
done
if [ "$(uname -m)" != "x86_64" ]; then
    echo "This script installs the x86_64 server; this machine is $(uname -m)." >&2
    exit 1
fi
[ -f "$REPO/resources/gsa/meta.xml" ] || { echo "Run from a gsa-mta checkout." >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$DEST"

echo "Downloading MTA:SA server into $DEST"
curl -fsSL --retry 3 -o "$WORK/server.tar.gz" "$SERVER_URL"
tar -xzf "$WORK/server.tar.gz" -C "$WORK"
# Server binaries are replaced; mods/ (configuration, accounts, logs) is kept.
cp -a "$WORK/multitheftauto_linux_x64/." "$DEST/"

DM="$DEST/mods/deathmatch"
mkdir -p "$DM/resources"
if [ ! -f "$DM/mtaserver.conf" ]; then
    echo "Installing default configuration"
    curl -fsSL --retry 3 -o "$WORK/baseconfig.tar.gz" "$CONFIG_URL"
    tar -xzf "$WORK/baseconfig.tar.gz" -C "$WORK"
    for f in "$WORK"/baseconfig/*; do
        [ -e "$DM/$(basename "$f")" ] || cp "$f" "$DM/"
    done
fi
if [ ! -d "$DM/resources/[gamemodes]" ]; then
    echo "Installing default resources (play gamemode, freeroam, admin, ...)"
    curl -fsSL --retry 3 -o "$WORK/resources.zip" "$RESOURCES_URL"
    unzip -q -o "$WORK/resources.zip" -d "$DM/resources"
fi

echo "Copying GSA resource"
rm -rf "$DM/resources/gsa"
cp -a "$REPO/resources/gsa" "$DM/resources/gsa"

CONF="$DM/mtaserver.conf"
if ! grep -q '<resource src="gsa"' "$CONF"; then
    # Insert before the closing tag so the resource starts with the server.
    sed -i 's#</config>#    <resource src="gsa" startup="1" protected="0"/>\n</config>#' "$CONF"
    echo "Enabled gsa in mtaserver.conf"
fi
chmod +x "$DEST/mta-server64"

cat <<EOF

Done. Start the server with:
  cd "$DEST" && ./mta-server64
Then connect an MTA client to <this machine's IP>:22003 (127.0.0.1 locally).
Ports: 22003/udp (game), 22005/tcp (resource downloads), 22126/udp (server list).
EOF
