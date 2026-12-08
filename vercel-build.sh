#!/usr/bin/env bash
set -euo pipefail

FLUTTER_DIR="/tmp/flutter"
if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  git clone --depth 1 --branch stable https://github.com/flutter/flutter.git "$FLUTTER_DIR"
fi

export PATH="$FLUTTER_DIR/bin:$PATH"
flutter config --enable-web
flutter precache --web

if [ ! -f web/index.html ]; then
  flutter create --platforms=web .
fi

flutter pub get

# Production must never silently ship without its Supabase connection settings.
# Preview builds may compile without production credentials; the app then keeps
# database writes disabled until a dedicated staging backend is configured.
if [ "${VERCEL_ENV:-}" = "production" ]; then
  : "${SUPABASE_URL:?Missing production SUPABASE_URL}"
  : "${SUPABASE_PUBLISHABLE_KEY:?Missing production SUPABASE_PUBLISHABLE_KEY}"
fi

flutter build web --release \
  --dart-define=APP_ENV="${APP_ENV:-${VERCEL_ENV:-development}}" \
  --dart-define=SUPABASE_URL="${SUPABASE_URL:-}" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="${SUPABASE_PUBLISHABLE_KEY:-}"
