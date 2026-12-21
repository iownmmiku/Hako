# 构建 Windows release，并打包成 dist\Hako-<版本>-windows-x64.zip。
# 需要 Visual Studio 或 Build Tools 的 C++ 桌面开发组件（MSVC、CMake、Windows SDK）。
# 和 APK 一样，请在纯 ASCII 路径的工程副本里运行：
#   powershell -ExecutionPolicy Bypass -File tool\build_windows.ps1
Set-Location (Split-Path -Parent $PSScriptRoot)
# flutter 和 node 会往 stderr 打进度，不能当成失败。
$ErrorActionPreference = 'Continue'

node tool\fetch_sqlite_prebuilt.mjs
if ($LASTEXITCODE -ne 0) { Write-Warning '没能预先下载 SQLite，构建钩子会自己再试。' }

& flutter --no-version-check pub get
$pubCode = $LASTEXITCODE
# 没开 Windows 开发者模式时建不了插件的符号链接：依赖有变化时 pub get 直接失败，没变化时
# 要到 build 才失败。目录联接不需要权限，Flutter 也认已经存在的链接，所以按
# .flutter-plugins-dependencies 先补上。
if (Test-Path .flutter-plugins-dependencies) {
    $deps = Get-Content -Raw -Encoding UTF8 .flutter-plugins-dependencies | ConvertFrom-Json
    $links = 'windows\flutter\ephemeral\.plugin_symlinks'
    New-Item -ItemType Directory -Force $links | Out-Null
    foreach ($plugin in $deps.plugins.windows) {
        $link = Join-Path $links $plugin.name
        if (-not (Test-Path $link)) { cmd /c mklink /J "$link" "$($plugin.path.TrimEnd('\', '/'))" | Out-Null }
    }
}
if ($pubCode -ne 0) {
    & flutter --no-version-check pub get
    if ($LASTEXITCODE -ne 0) { exit 1 }
}
& flutter --no-version-check build windows --release --no-pub
if ($LASTEXITCODE -ne 0) { exit 1 }

# 附上 VC++ 运行库，没装过运行库的电脑解压后也能直接打开。
$release = 'build\windows\x64\runner\Release'
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory | Sort-Object FullName -Descending | Select-Object -First 1
if (-not $crt) { Write-Error '找不到 VC++ 运行库（VC\Redist\MSVC）'; exit 1 }
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Copy-Item (Join-Path $crt.FullName $dll) $release -Force
}

$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value
$name = "Hako-$version-windows-x64"
$stage = Join-Path $env:TEMP "hako-pack-$PID"
New-Item -ItemType Directory -Force (Join-Path $stage $name) | Out-Null
Copy-Item "$release\*" (Join-Path $stage $name) -Recurse
New-Item -ItemType Directory -Force dist | Out-Null
$zip = Join-Path (Resolve-Path dist) "$name.zip"
if (Test-Path $zip) { Remove-Item $zip }
& "$env:SystemRoot\System32\tar.exe" -a -c -f $zip -C $stage $name
$code = $LASTEXITCODE
Remove-Item $stage -Recurse -Force
if ($code -ne 0) { exit $code }
Write-Output "已打包：dist\$name.zip"
