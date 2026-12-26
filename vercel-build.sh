#!/usr/bin/env bash
set -euo pipefail

FLUTTER_DIR="/tmp/flutter"
if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  git clone --depth 1 --branch 3.50.3 https://github.com/flutter/flutter.git "$FLUTTER_DIR"
fi

export PATH="$FLUTTER_DIR/bin:$PATH"
flutter config --enable-web
flutter precache --web

if [ ! -f web/index.html ]; then
  flutter create --platforms=web .
fi

: "${SUPABASE_URL:?SUPABASE_URL is required for this deployment}"
: "${SUPABASE_PUBLISHABLE_KEY:?SUPABASE_PUBLISHABLE_KEY is required for this deployment}"
APP_ENV="${APP_ENV:-development}"

# Fail instead of silently rewriting pubspec.lock when dependency resolution drifts.
flutter pub get --enforce-lockfile
git diff --exit-code -- pubspec.lock
# Tests run in the dedicated final verification phase, not during deployment.
flutter build web --release \
  --dart-define=APP_ENV="$APP_ENV" \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"