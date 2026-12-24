# Builds the release package mousecheck.zip from this repository. Run on 64-bit Windows
# with .NET Framework 4.8, Node.js 20+ and the MoonBit toolchain on PATH.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
& (Join-Path $PSScriptRoot 'build.ps1')
Push-Location $root
try {
    & moon build --target js
    if ($LASTEXITCODE) { throw 'MoonBit debug build failed' }
    & node demo.cjs
    if ($LASTEXITCODE) { throw 'demo page failed' }
    $moonHome = if ($env:MOON_HOME) { $env:MOON_HOME } else { Join-Path $env:USERPROFILE '.moon' }
    $core = Join-Path $moonHome 'lib\core'
    $out = Join-Path $root '_build\release'
    $pkg = Join-Path $out 'mousecheck'
    if (Test-Path $out) { Remove-Item -Recurse -Force $out }
    New-Item -ItemType Directory -Force -Path (Join-Path $pkg 'tools'), (Join-Path $pkg 'third-party\core') | Out-Null
    Copy-Item 'windows\TinyTodo.exe' (Join-Path $pkg '别漏了.exe')
    Copy-Item 'windows\先读我.txt', 'windows\模型设置示意.png', 'README.md', 'LICENSE' $pkg
    Copy-Item '_build\js\release\build\mousecheck.js' (Join-Path $pkg 'tools\mousecheck.cjs')
    Copy-Item 'hook.cjs', 'hook-test.cjs', 'windows\smoke.cjs' (Join-Path $pkg 'tools')
    Copy-Item '_build\mousecheck.html' (Join-Path $pkg 'tools')
    Copy-Item (Join-Path $core 'LICENSE'), (Join-Path $core 'NOTICE') (Join-Path $pkg 'third-party\core')
    Compress-Archive -Path $pkg -DestinationPath (Join-Path $out 'mousecheck.zip')
    Write-Host ('Package: ' + (Join-Path $out 'mousecheck.zip'))
} finally { Pop-Location }
