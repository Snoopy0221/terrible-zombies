<#
.SYNOPSIS
    Exports a playable Windows build of Terrible Zombies into Builds\.

.DESCRIPTION
    Every successful build gets its own folder, named after the game version
    (application/config/version in project.godot), the date and time, and the
    Git commit:

        Builds\v0.4.0_2026-12-20_1432_2d42f9b\
            TerribleZombies.exe                     whole game in one file, no Godot needed
            BUILD_INFO.txt                          version, date, commit, recent changes
            TerribleZombies-v0.4.0-windows-x64.zip  exe + BUILD_INFO, for GitHub Releases

    The export goes to a temporary folder first and is only moved into Builds\
    if Godot succeeds and the exe is there, so Builds\ only ever holds working
    builds. "-dirty" is added to the folder name if there were uncommitted changes.

.PARAMETER Bump
    Raise the version in project.godot before building: patch (0.4.0 -> 0.4.1),
    minor (0.4.0 -> 0.5.0) or major (0.4.0 -> 1.0.0).

.PARAMETER Debug
    Export a debug build (dev overlay and hotkeys on) instead of a release build.

.PARAMETER Publish
    After building, create a GitHub Release tagged v<version> with the zip
    attached (needs the GitHub CLI signed in, a clean working tree, and the
    commit pushed). Without this switch nothing is uploaded anywhere.

.PARAMETER Godot
    Path to the Godot editor exe. Defaults to $env:GODOT, then the Steam install.

.EXAMPLE
    .\tools\build.ps1
    .\tools\build.ps1 -Bump patch
    .\tools\build.ps1 -Publish
#>
param(
    [ValidateSet("", "patch", "minor", "major")]
    [string]$Bump = "",
    [switch]$Debug,
    [switch]$Publish,
    [string]$Godot = ""
)

$ErrorActionPreference = "Stop"
$projectDir = Split-Path -Parent $PSScriptRoot
$buildsDir = Join-Path $projectDir "Builds"
$projectFile = Join-Path $projectDir "project.godot"
$presetName = "Windows Desktop"
$exeName = "TerribleZombies.exe"

function Write-Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }
function Stop-Build([string]$text) { Write-Host "BUILD FAILED: $text" -ForegroundColor Red; exit 1 }
# Runs git quietly: Windows PowerShell 5.1 turns anything a native command writes
# to stderr into an error, which would stop the build on harmless messages.
function Invoke-Git {
    $saved = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try { $out = & git @args 2>$null } finally { $ErrorActionPreference = $saved }
    return $out
}

# --- Find Godot ---------------------------------------------------------
if (-not $Godot) { $Godot = $env:GODOT }
if (-not $Godot) {
    $Godot = "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
}
if (-not (Test-Path $Godot)) {
    Stop-Build "Godot not found at '$Godot'. Pass -Godot <path to godot exe> or set `$env:GODOT."
}

# --- Version --------------------------------------------------------------
$projectText = [System.IO.File]::ReadAllText($projectFile)
$versionMatch = [regex]::Match($projectText, 'config/version="([0-9]+)\.([0-9]+)\.([0-9]+)"')
if (-not $versionMatch.Success) {
    Stop-Build "project.godot has no application/config/version like ""0.4.0"". Set it in Project Settings > Application > Config."
}
$major = [int]$versionMatch.Groups[1].Value
$minor = [int]$versionMatch.Groups[2].Value
$patch = [int]$versionMatch.Groups[3].Value
switch ($Bump) {
    "major" { $major++; $minor = 0; $patch = 0 }
    "minor" { $minor++; $patch = 0 }
    "patch" { $patch++ }
}
$version = "$major.$minor.$patch"
if ($Bump) {
    $projectText = $projectText.Substring(0, $versionMatch.Index) + "config/version=""$version""" `
        + $projectText.Substring($versionMatch.Index + $versionMatch.Length)
    [System.IO.File]::WriteAllText($projectFile, $projectText, (New-Object System.Text.UTF8Encoding $false))
    Write-Step "Version bumped to $version (remember to commit project.godot)"
}

# --- Git info -------------------------------------------------------------
Push-Location $projectDir
try {
    $commit = (Invoke-Git rev-parse --short HEAD)
    if (-not $commit) { $commit = "nogit" }
    $dirtyLines = (Invoke-Git status --porcelain --untracked-files=no)
    $isDirty = [bool]$dirtyLines
    $lastTag = (Invoke-Git describe --tags --abbrev=0)
    if ($lastTag) {
        $changes = (Invoke-Git log --pretty=format:"- %s" "$lastTag..HEAD")
    } else {
        $changes = (Invoke-Git log --pretty=format:"- %s" -n 15)
    }
} finally {
    Pop-Location
}

$now = Get-Date
$stamp = $now.ToString("yyyy-MM-dd_HHmm")
$buildName = "v${version}_${stamp}_$commit"
if ($isDirty) { $buildName += "-dirty" }
$mode = if ($Debug) { "debug" } else { "release" }
$finalDir = Join-Path $buildsDir $buildName
if (Test-Path $finalDir) { Stop-Build "$finalDir already exists; wait a minute and build again." }

# --- Export to a temporary folder ----------------------------------------
$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("tz_build_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempDir | Out-Null
$tempExe = Join-Path $tempDir $exeName
$logFile = Join-Path $tempDir "export.log"

Write-Step "Exporting $mode build v$version ($commit) with Godot"
$exportFlag = if ($Debug) { "--export-debug" } else { "--export-release" }
$godotArgs = @("--headless", "--path", "`"$projectDir`"", $exportFlag, "`"$presetName`"", "`"$tempExe`"")
$proc = Start-Process -FilePath $Godot -ArgumentList $godotArgs -NoNewWindow -Wait -PassThru `
    -RedirectStandardOutput $logFile -RedirectStandardError "$logFile.err"
$exportLog = (Get-Content $logFile -Raw -ErrorAction SilentlyContinue) + (Get-Content "$logFile.err" -Raw -ErrorAction SilentlyContinue)

if ($proc.ExitCode -ne 0 -or -not (Test-Path $tempExe) -or (Get-Item $tempExe).Length -lt 1MB) {
    Write-Host $exportLog
    Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    Stop-Build "Godot export failed (exit code $($proc.ExitCode)). Nothing was added to Builds\."
}
$scriptErrors = [regex]::Matches($exportLog, "(?m)^SCRIPT ERROR.*$")
if ($scriptErrors.Count -gt 0) {
    $scriptErrors | ForEach-Object { Write-Host $_.Value -ForegroundColor Red }
    Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    Stop-Build "the export reported script errors. Nothing was added to Builds\."
}

# --- Build info -----------------------------------------------------------
$godotVersion = (Get-Content $logFile -TotalCount 1 -ErrorAction SilentlyContinue)
if ($godotVersion -match "Godot Engine (v\S+)") { $godotVersion = $Matches[1] }
$exeSize = [math]::Round((Get-Item $tempExe).Length / 1MB, 1)
$exeHash = (Get-FileHash $tempExe -Algorithm SHA256).Hash.ToLower()
$info = @(
    "Terrible Zombies v$version",
    "",
    "Build:     $buildName",
    "Type:      $mode",
    "Date:      $($now.ToString("yyyy-MM-dd HH:mm"))",
    "Commit:    $commit$(if ($isDirty) { ' (with uncommitted changes)' })",
    "Godot:     $godotVersion",
    "Platform:  Windows 64-bit",
    "File:      $exeName ($exeSize MB)",
    "SHA-256:   $exeHash",
    "",
    "How to play: unzip anywhere and double-click $exeName. Godot is not needed.",
    "Windows may warn that the app is from an unknown publisher (the exe isn't",
    "code-signed): click 'More info' then 'Run anyway'.",
    "",
    "Controls: WASD move, mouse look, Shift sprint, C slide, Space jump, left click shoot,",
    "right click aim, R reload, V knife, Esc frees the mouse.",
    "",
    "Changes$(if ($lastTag) { " since $lastTag" } else { ' (latest commits)' }):"
) + @($changes)
$infoFile = Join-Path $tempDir "BUILD_INFO.txt"
[System.IO.File]::WriteAllLines($infoFile, [string[]]$info)

$zipName = "TerribleZombies-v$version-windows-x64$(if ($Debug) { '-debug' }).zip"
$zipPath = Join-Path $tempDir $zipName
Compress-Archive -Path $tempExe, $infoFile -DestinationPath $zipPath

# --- Move into Builds\ ----------------------------------------------------
if (-not (Test-Path $buildsDir)) { New-Item -ItemType Directory -Path $buildsDir | Out-Null }
New-Item -ItemType Directory -Path $finalDir | Out-Null
Move-Item $tempExe, $infoFile, $zipPath -Destination $finalDir
Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue
[System.IO.File]::WriteAllText((Join-Path $buildsDir "LATEST.txt"), "$buildName`r`n")

Write-Host ""
Write-Host "BUILD OK: Builds\$buildName" -ForegroundColor Green
Write-Host "  $exeName  ($exeSize MB)"
Write-Host "  $zipName  <- upload this to GitHub Releases"

# --- Optional: publish to GitHub Releases ---------------------------------
if ($Publish) {
    if ($isDirty) { Stop-Build "not publishing: commit your changes first, so the release matches a commit." }
    Push-Location $projectDir
    try {
        $tag = "v$version"
        Invoke-Git fetch --tags --quiet | Out-Null
        if (Invoke-Git tag --list $tag) { Stop-Build "tag $tag already exists. Bump the version (-Bump patch) and build again." }
        $unpushed = (Invoke-Git log --oneline "@{u}..HEAD")
        if ($unpushed) { Stop-Build "not publishing: push your commits first (git push)." }
        Write-Step "Creating GitHub Release $tag"
        $ErrorActionPreference = "Continue"  # gh prints progress on stderr
        gh release create $tag (Join-Path $finalDir $zipName) --target (Invoke-Git rev-parse HEAD) `
            --title "Terrible Zombies $tag" --notes-file (Join-Path $finalDir "BUILD_INFO.txt")
        if ($LASTEXITCODE -ne 0) { Stop-Build "gh release create failed (is the GitHub CLI signed in? run: gh auth status)" }
        Write-Host "RELEASED: $tag" -ForegroundColor Green
    } finally {
        Pop-Location
    }
}
