@echo off
rem Full check before committing: static analysis + all tests (also writes page screenshots to build\screenshots\).
setlocal
cd /d "%~dp0.."

rem flutter test needs the host SQLite library, which the sqlite3 build hook would otherwise
rem download from GitHub without a timeout.
node tool\fetch_sqlite_prebuilt.mjs
if errorlevel 1 echo [warn] Could not pre-fetch SQLite, the test run will try to download it.

call flutter --no-version-check analyze
if errorlevel 1 exit /b 1

call flutter --no-version-check test
if errorlevel 1 exit /b 1

echo.
echo Page screenshots are in build\screenshots\
