param([switch]$Ext)
# Prepares the bench before a run: copies LootTrailForever_Dev into bench/dev
# (its .toc renamed LootTrailForever.toc). With -Ext, also rebuilds bench/ext
# from the installed addons, for tests3 and tests4: copies of other authors'
# files and a sample of forever-db, local test data only (ignored by git,
# never published).
#   powershell -ExecutionPolicy Bypass -File prepare.ps1 [-Ext]
$ErrorActionPreference = 'Stop'
$enc = New-Object System.Text.UTF8Encoding($false)
$ad = 'D:\Jeux\Battle.net\World of Warcraft\_forever_\Interface\AddOns'
$src = 'D:\Projets\LootFinder\LootTrailForever_Dev'
$bench = 'D:\Projets\LootFinder\banc-de-test\bench'
$dst = "$bench\dev"

robocopy $src $dst /MIR /XD .git .claude dist /XF LootTrailForever.toc /NFL /NDL /NJH /NJS /NP | Out-Null
Copy-Item "$dst\LootTrailForever_Dev.toc" "$dst\LootTrailForever.toc" -Force
$diff = 0
Get-ChildItem $src -Recurse -File -Filter *.lua | Where-Object { $_.FullName -notmatch '\\dist\\' } | ForEach-Object {
    $rel = $_.FullName.Substring($src.Length)
    if ((Get-FileHash $_.FullName).Hash -ne (Get-FileHash (Join-Path $dst $rel)).Hash) { $diff++ }
}
"dev synced, files differing: $diff"

if (-not $Ext) { exit 0 }
$x = "$bench\ext"
New-Item -ItemType Directory -Force $x | Out-Null
Copy-Item "$ad\Polestar\Lookup\Codex.lua" "$x\Codex.lua" -Force
Copy-Item "$ad\Polestar_Codex\*.lua" $x -Force
(Get-Content "$ad\Polestar_Codex\Polestar_Codex.toc" | Where-Object { $_ -match '\.lua' }) -join ',' | Out-File "$x\codex_order.txt" -Encoding ascii
foreach ($f in 'Dungeons', 'SharedLoot', 'ArrowNpcIds') { Copy-Item "$ad\ForeverDungeonJournal\Data\$f.lua" $x -Force }
Copy-Item "$ad\AtlasLootClassic\ItemDB\ItemDB.lua" "$x\AL_ItemDB.lua" -Force
Copy-Item "$ad\AtlasLootClassic\Data\Droprate.lua" "$x\AL_Droprate.lua" -Force
Copy-Item "$ad\AtlasLootClassic_DungeonsAndRaids\data.lua" "$x\AL_data.lua" -Force
Copy-Item "$ad\AtlasLootClassic_DungeonsAndRaids\data-tbc.lua" "$x\AL_data_tbc.lua" -Force
Copy-Item "$ad\AtlasLootClassic_DungeonsAndRaids\droprate.lua" "$x\AL_droprate_data.lua" -Force
Copy-Item "$ad\QuestieDB\support\Forever\DropTables\classicItemDrops.lua" "$x\Q_drops.lua" -Force
Copy-Item "$ad\QuestieDB\support\Forever\DropTables\itemDropCorrections.lua" "$x\Q_fixes.lua" -Force
# forever-db: a real but shorter sample of its light tables
$out = New-Object Text.StringBuilder
[void]$out.AppendLine('ForeverDB = {} local D = ForeverDB D.drop={} D.odrop={} D.idrop={} D.npc={} D.obj={} D.item={} D.spm={} local t')
$use = 'drop', 'odrop', 'idrop', 'npc', 'obj', 'item', 'spm'; $cur = ''; $n = 0
foreach ($k in '', '_2', '_3', '_4') {
    foreach ($l in [IO.File]::ReadLines("$ad\ForeverDB\ForeverDB$k.lua", $enc)) {
        if ($l -match 'local t = D\.(\w+)') { $cur = $Matches[1]; if ($cur -in $use) { [void]$out.AppendLine("t = D.$cur") }; continue }
        if ($l.StartsWith('end)()')) { $cur = ''; continue }
        if ($cur -notin $use -or -not $l.StartsWith('t[')) { continue }
        $n++
        $fv = $l -match '^t\["?c?2[0-9]\d{4}"?\]' -or ($cur -eq 'drop' -and $l -match '[\{,]2[0-9]\d{4},')
        if ($fv -or $n % 20 -eq 0 -or $l -match '^t\[(5191|2874)\]') { [void]$out.AppendLine($l.TrimEnd()) }
    }
}
[IO.File]::WriteAllText("$x\FDB.lua", $out.ToString(), $enc)
"ext rebuilt: " + (Get-ChildItem $x -File).Count + " files, FDB sample " + [math]::Round((Get-Item "$x\FDB.lua").Length / 1KB) + " KB"
"codex order: " + (Get-Content "$x\codex_order.txt")
