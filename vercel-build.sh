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

flutter pub get
git diff --exit-code -- pubspec.lock
flutter build web --release \
  --dart-define=APP_ENV=production \
  --dart-define=SUPABASE_URL=https://oogqvkespiaevnmuvozb.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ZkepoPqp3at7RJTkJvCMGw_Xl9aQadp


