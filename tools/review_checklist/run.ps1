param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ToolArgs
)

$ErrorActionPreference = "Stop"
$toolDir = $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $toolDir "..\..")).Path
$exePath = Join-Path $toolDir "review_checklist.exe"

function Ensure-MsvcLibEnv {
    if ($env:LIB -and ($env:LIB -like "*MSVC*" -or $env:LIB -like "*Windows Kits*")) {
        return
    }
    $msvcLib = Get-ChildItem "C:\Program Files\Microsoft Visual Studio\*\*\VC\Tools\MSVC\*\lib\x64" -Directory -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    $sdkDir = Get-ChildItem "C:\Program Files (x86)\Windows Kits\10\Lib" -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if ($msvcLib -and $sdkDir) {
        $env:LIB = "$($msvcLib.FullName);$($sdkDir.FullName)\um\x64;$($sdkDir.FullName)\ucrt\x64"
    }
}

$needsBuild = -not (Test-Path $exePath)
if (-not $needsBuild) {
    $exeTime = (Get-Item $exePath).LastWriteTimeUtc
    $newerSrc = Get-ChildItem $toolDir -Filter "*.blood" | Where-Object { $_.LastWriteTimeUtc -gt $exeTime }
    if ($newerSrc) { $needsBuild = $true }
}

if ($needsBuild) {
    Ensure-MsvcLibEnv
    Push-Location $toolDir
    try {
        blood build -o review_checklist.exe
    } finally {
        Pop-Location
    }
}

if (-not $ToolArgs -or $ToolArgs.Count -eq 0) {
    & $exePath serve --root $repoRoot
} else {
    & $exePath @ToolArgs --root $repoRoot
}
