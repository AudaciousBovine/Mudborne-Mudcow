# Copies every mod in ..\src into Mudborne's local mods folder
# (%APPDATA%\Mudborne\mods), replacing older copies.
# Run from anywhere:  powershell -ExecutionPolicy Bypass -File tools\install.ps1

$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot '..\src'
$target = Join-Path $env:APPDATA 'Mudborne\mods'

if (-not (Test-Path $target)) {
    New-Item -ItemType Directory -Path $target | Out-Null
}

Get-ChildItem -Path $source -Directory | ForEach-Object {
    $dest = Join-Path $target $_.Name
    # /MIR keeps the installed copy identical to the repo (removes stale files)
    robocopy $_.FullName $dest /MIR /NJH /NJS /NFL /NDL | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Copy failed for $($_.Name)" }
    Write-Host "Installed $($_.Name)"
}
Write-Host "Done. Restart Mudborne to load the changes."
