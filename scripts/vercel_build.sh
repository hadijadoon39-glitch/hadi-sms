#!/usr/bin/env bash
# Vercel build script for HADI SMS (Flutter web).
# Vercel has no Flutter preset/SDK, so install Flutter 3.41.9 here,
# then build the web app. Output goes to build/web (see vercel.json).
set -e

FLUTTER_DIR="$HOME/flutter"

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  echo "Installing Flutter 3.41.9..."
  rm -rf "$FLUTTER_DIR"
  git clone https://github.com/flutter/flutter.git -b 3.41.9 --depth 1 "$FLUTTER_DIR"
fi

export PATH="$FLUTTER_DIR/bin:$PATH"

flutter --version
flutter pub get
flutter build web --release
