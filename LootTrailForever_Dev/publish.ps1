# Builds the CurseForge zip from this development copy: the folder and the
# .toc get their public name back, "-dev" leaves the version. Nothing is sent
# anywhere and the installed CurseForge copy is not touched.
# A second folder goes with it, for a few versions: the addon's former name,
# LootFinderForever, with no code, to bring the players' settings over.
#   powershell -ExecutionPolicy Bypass -File publish.ps1
param([string]$OutDir = (Join-Path $PSScriptRoot 'dist'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$utf8 = New-Object System.Text.UTF8Encoding($false)

$toc = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'LootTrailForever_Dev.toc'), $utf8)
$former = Join-Path (Split-Path $PSScriptRoot) 'LootFinderForever_Dev'
$formerToc = [IO.File]::ReadAllText((Join-Path $former 'LootFinderForever_Dev.toc'), $utf8)
function Get-PublicToc($text) {
    $text = $text.Replace(' |cffff8000DEV|r', '').Replace('LootTrailForever_Dev', 'LootTrailForever').Replace('LootFinderForever_Dev', 'LootFinderForever')
    $text = [regex]::Replace($text, '(?m)^(## Version: \S+?)-dev\s*?$', '$1')
    if ($text -match '(?i)_dev|-dev|cffff8000') { throw 'A .toc still mentions the development copy.' }
    $text
}
$toc = Get-PublicToc $toc
$formerToc = Get-PublicToc $formerToc
$version = [regex]::Match($toc, '(?m)^## Version: (\S+)').Groups[1].Value
$formerToc = [regex]::Replace($formerToc, '(?m)^## Version: \S+', "## Version: $version")

# every file the .toc lists must be there
$toc -split "\r?\n" | Where-Object { $_.Trim() -and -not $_.StartsWith('#') } | ForEach-Object {
    if (-not (Test-Path (Join-Path $PSScriptRoot $_.Trim()))) { throw "Missing file: $_" }
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
$zip = Join-Path $OutDir "LootTrailForever-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Confirm:$false }
$archive = [IO.Compression.ZipFile]::Open($zip, 'Create')
try {
    $count = 2
    foreach ($t in @(@('LootTrailForever', $toc), @('LootFinderForever', $formerToc))) {
        $entry = $archive.CreateEntry("$($t[0])/$($t[0]).toc")
        $writer = New-Object IO.StreamWriter($entry.Open(), $utf8)
        $writer.Write($t[1])
        $writer.Dispose()
    }
    foreach ($f in 'Former.lua', 'Bindings.xml') {
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $former $f), "LootFinderForever/$f")
        $count++
    }
    foreach ($f in Get-ChildItem $PSScriptRoot -Recurse -File) {
        $r = $f.FullName.Substring($PSScriptRoot.Length + 1).Replace('\', '/')
        if ($r -match '^(dist|tools|\.[^/]+)/' -or $r -match '\.(ps1|toc|bak)$' -or $r -match '^\.') { continue }
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $f.FullName, "LootTrailForever/$r")
        $count++
    }
} finally {
    $archive.Dispose()
}
Write-Output "$zip ($count files, version $version)"
