@echo off
rem Build release APKs and copy them to dist\.
rem --no-version-check is required: the version check talks to GitHub and hangs on this network.
setlocal
cd /d "%~dp0.."

rem The sqlite3 build hook downloads a prebuilt library from GitHub and has no timeout,
rem so fetch it here first (with retries) and let the hook reuse it from its cache.
node tool\fetch_sqlite_prebuilt.mjs
if errorlevel 1 echo [warn] Could not pre-fetch SQLite, the build hook will try on its own.

call flutter --no-version-check pub get
if errorlevel 1 exit /b 1

call flutter --no-version-check build apk --release --split-per-abi
if errorlevel 1 exit /b 1

if not exist dist mkdir dist
for %%A in (arm64-v8a armeabi-v7a x86_64) do (
    copy /y "build\app\outputs\flutter-apk\app-%%A-release.apk" "dist\" >nul
)
echo.
echo APKs copied to dist\ : arm64-v8a (most phones), armeabi-v7a, x86_64 (emulators)
