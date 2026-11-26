@echo off
setlocal
cd /d "%~dp0"
if not exist web\index.html (
  echo Generating Flutter Web platform files...
  flutter create --platforms=web .
  if errorlevel 1 (
    pause
    exit /b 1
  )
)
flutter pub get && flutter build web --release --dart-define=APP_ENV=production --dart-define=SUPABASE_URL=https://oogqvkespiaevnmuvozb.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ZkepoPqp3at7RJTkJvCMGw_Xl9aQadp
if errorlevel 1 pause
