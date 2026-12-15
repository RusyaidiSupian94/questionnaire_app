#!/usr/bin/env bash
# Builds the Flutter web app and copies it into the API's wwwroot so one port serves everything.
set -euo pipefail
cd "$(dirname "$0")/.."

export PATH="$HOME/flutter/bin:$PATH"

(cd app && flutter pub get && flutter build web --release)

WWWROOT="api/wwwroot"
mkdir -p "$WWWROOT"
find "$WWWROOT" -mindepth 1 ! -name '.gitkeep' -delete
cp -r app/build/web/. "$WWWROOT/"
echo "Flutter build copied to $WWWROOT"
