#!/bin/sh
# uninstall.sh — remove the `wadb` command installed by install.sh.
BASE="$(cd "$(dirname "$0")" && pwd)"

removed=0
for BIN in "${PREFIX:-}/bin" "$HOME/.local/bin"; do
    [ -n "$BIN" ] || continue
    T="$BIN/wadb"
    if [ -L "$T" ]; then
        rm -f "$T" && { echo "removed $T"; removed=1; }
    elif [ -f "$T" ]; then
        rm -f "$T" && { echo "removed $T"; removed=1; }
    fi
done

[ "$removed" -eq 1 ] || echo "nothing to remove (wadb not installed)"
