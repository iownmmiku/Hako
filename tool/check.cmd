@echo off
rem 提交前运行 Hako 的全部检查，页面截图会写入 build\screenshots\
setlocal
cd /d "%~dp0.."

rem 测试进程需要直连本机，即使设置了 HTTP 代理也要绕过 localhost
set "NO_PROXY=localhost,127.0.0.1,::1,%NO_PROXY%"
node --test tool/sdk_tests/*.test.mjs
if errorlevel 1 exit /b 1

rem 预取测试需要的 SQLite 库，避免构建钩子无限等待 GitHub
node tool\fetch_sqlite_prebuilt.mjs
if errorlevel 1 echo [warn] Could not pre-fetch SQLite, the test run will try to download it.

rem 项目路径含非 ASCII 字符时，在临时副本中运行 analyze
node tool\analyze_copy.mjs
if %errorlevel% neq 0 exit /b %errorlevel%

rem 在原项目里运行测试，避免自动触发 pub get
call flutter --no-version-check test --no-pub
if errorlevel 1 exit /b 1

echo.
echo Page screenshots are in build\screenshots\
