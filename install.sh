#!/bin/sh
# install.sh — put the `wadb` command on PATH via symlink.
set -e

BASE="$(cd "$(dirname "$0")" && pwd)"
SRC="$BASE/bin/wadb"

[ -f "$SRC" ] || { echo "ERROR: $SRC not found"; exit 1; }
chmod +x "$SRC"

# Prefer $PREFIX/bin (Termux), else ~/.local/bin.
if [ -n "${PREFIX:-}" ] && [ -d "$PREFIX/bin" ] && [ -w "$PREFIX/bin" ]; then
    BIN="$PREFIX/bin"
else
    BIN="$HOME/.local/bin"
    mkdir -p "$BIN"
fi

TARGET="$BIN/wadb"
ln -sf "$SRC" "$TARGET"
echo "installed: $TARGET -> $SRC"

case ":$PATH:" in
    *":$BIN:"*) ;;
    *) echo "NOTE: add $BIN to PATH (e.g. echo 'export PATH=\"$BIN:\$PATH\"' >> ~/.bashrc)";;
esac

echo "try: wadb help"
