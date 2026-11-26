@echo off
setlocal
cd /d "%~dp0"
flutter run -d windows --dart-define=SUPABASE_URL=https://oogqvkespiaevnmuvozb.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ZkepoPqp3at7RJTkJvCMGw_Xl9aQadp
if errorlevel 1 pause
