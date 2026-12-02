#!/bin/sh
# Termux:Boot startup script.
# Install: cp this file to ~/.termux/boot/ and chmod +x
# Adjust APP_DIR to where the repo was cloned.
APP_DIR="${APP_DIR:-$HOME/apps/termux-android}"

termux-wake-lock 2>/dev/null
cd "$APP_DIR" || exit 1
sh ./run.sh start
