@echo off
REM ============================================================
REM  SMART SERVE - one-time setup for Windows
REM  Run from the SmartServe folder:  setup.bat
REM ============================================================
echo.
echo [1/4] Generating Android platform files for your Flutter version...
call flutter create . --org com.smartserve --project-name smart_serve --platforms android
if errorlevel 1 goto :error

echo.
echo [2/4] Applying Smart Serve Android settings (permissions, minSdk, maps key, icons)...
call dart run tool/setup_android.dart
if errorlevel 1 goto :error

echo.
echo [3/4] Installing Flutter packages...
call flutter pub get
if errorlevel 1 goto :error

echo.
echo [4/4] Creating run_config.json (edit it with your values)...
if not exist run_config.json copy run_config.example.json run_config.json >nul

echo.
echo ============================================================
echo  Done!  Next:
echo    1. Start the backend  (see README.md, section 4)
echo    2. Start an Android emulator or connect your phone
echo    3. flutter run --dart-define-from-file=run_config.json
echo ============================================================
goto :eof

:error
echo.
echo Setup failed. Make sure Flutter is installed and "flutter doctor" shows no Android errors.
exit /b 1
