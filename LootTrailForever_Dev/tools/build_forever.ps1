# Builds Data/Forever.lua from the installed forever-db (by Fatedfr) and checks
# it against Questie's Wowhead chances. Needs both addons installed. Nothing
# is downloaded, and only Data/Forever.lua is written.
#   powershell -ExecutionPolicy Bypass -File tools\build_forever.ps1
# When this folder is not inside AddOns (a project folder linked into the
# game), give the game's AddOns folder:
#   powershell -ExecutionPolicy Bypass -File tools\build_forever.ps1 -AddOns "<...\_forever_\Interface\AddOns>"
# -Dev: another folder whose Data is read and written (update.py works on a copy).
param([string]$AddOns, [string]$Dev)
$ErrorActionPreference = 'Stop'
if (-not $Dev) { $Dev = Split-Path $PSScriptRoot -Parent }
$ad = if ($AddOns) { $AddOns } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent }
foreach ($f in 'ForeverDB\ForeverDB.lua', 'QuestieDB\support\Forever\DropTables\classicItemDrops.lua') {
    if (-not (Test-Path (Join-Path $ad $f))) { throw "Missing: $f in $ad (install the addon first, or pass -AddOns)" }
}
$toc = Get-Content (Join-Path $ad 'ForeverDB\ForeverDB.toc') -Encoding UTF8
if (-not ($toc -match '^## Author: Fatedfr')) { throw 'The ForeverDB folder is not forever-db by Fatedfr.' }
$version = (($toc -match '^## Version:')[0] -replace '^## Version:\s*', '').Trim()
Add-Type -Path (Join-Path $PSScriptRoot 'LootData.cs'), (Join-Path $PSScriptRoot 'BuildForever.cs') -ReferencedAssemblies System.Core
[BuildForever]::Run($ad, $Dev, $version, (Get-Date -Format 'yyyy-MM-dd'))
