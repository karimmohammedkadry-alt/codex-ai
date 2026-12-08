@echo off
setlocal
cd /d "%~dp0"
if not exist windows\CMakeLists.txt (
  echo Generating Windows desktop platform files...
  flutter config --enable-windows-desktop
  flutter create --platforms=windows .
  if errorlevel 1 (
    pause
    exit /b 1
  )
)
flutter pub get && flutter build windows --release --dart-define=APP_ENV=production --dart-define=SUPABASE_URL=https://oogqvkespiaevnmuvozb.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ZkepoPqp3at7RJTkJvCMGw_Xl9aQadp
if errorlevel 1 pause
