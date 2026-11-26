@echo off
setlocal
cd /d "%~dp0"
flutter devices
echo.
echo Make sure your Android phone is connected with USB debugging enabled.
flutter run -d android --dart-define=SUPABASE_URL=https://oogqvkespiaevnmuvozb.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ZkepoPqp3at7RJTkJvCMGw_Xl9aQadp
if errorlevel 1 pause
