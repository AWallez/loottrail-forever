param([string]$Ad, [string]$Saved)
$enc = [Text.Encoding]::UTF8
$inv = [Globalization.CultureInfo]::InvariantCulture
function Txt($f) { [IO.File]::ReadAllText((Join-Path $Ad $f), $enc) }
function Block($t, $name) {
    $m = [regex]::Match($t, "ns\.data\.$name\s*="); $j = $t.IndexOf("`n}", $m.Index)
    $t.Substring($m.Index, $j - $m.Index)
}
# --- the player's counts
$sv = [IO.File]::ReadAllText($Saved, $enc)
$i = $sv.IndexOf('["stats"]'); $k = $sv.IndexOf('{', $i); $d = 0; $e = $k
for (; $e -lt $sv.Length; $e++) { if ($sv[$e] -eq '{') { $d++ } elseif ($sv[$e] -eq '}') { $d--; if ($d -eq 0) { break } } }
$stats = $sv.Substring($k, $e - $k + 1)
$i = $stats.IndexOf('["npc"]'); $k = $stats.IndexOf('{', $i); $d = 0; $e = $k
for (; $e -lt $stats.Length; $e++) { if ($stats[$e] -eq '{') { $d++ } elseif ($stats[$e] -eq '}') { $d--; if ($d -eq 0) { break } } }
$npcPart = $stats.Substring($k, $e - $k + 1)
$own = @{}
foreach ($m in [regex]::Matches($npcPart, '\[(\d+)\]\s*=\s*\{([^{}]*)\}')) {
    $o = @{}; $n = 0
    foreach ($x in [regex]::Matches($m.Groups[2].Value, '\[(\d+)\]\s*=\s*(\d+)')) { $o[[int]$x.Groups[1].Value] = [int]$x.Groups[2].Value }
    $x = [regex]::Match($m.Groups[2].Value, '\["n"\]\s*=\s*(\d+)'); if ($x.Success) { $n = [int]$x.Groups[1].Value }
    $own[[int]$m.Groups[1].Value] = @{ n = $n; items = $o }
}
$kills = ($own.Values | ForEach-Object { $_.n } | Measure-Object -Sum).Sum
"player: $($own.Count) creatures, $kills kills, with 5 kills or more: $(@($own.Values | Where-Object { $_.n -ge 5 }).Count), Forever creatures: $(@($own.Keys | Where-Object { $_ -gt 250000 }).Count)"
# --- base
$c = Txt 'LootTrailForever_Dev\Data\Creatures.lua'; $r = Txt 'LootTrailForever_Dev\Data\References.lua'
$cre = @{}; foreach ($m in [regex]::Matches((Block $c 'creatures'), '\[(\d+)\]\s*=\s*"([^"]*)"')) { $cre[[int]$m.Groups[1].Value] = $m.Groups[2].Value }
$refs = @{}; foreach ($m in [regex]::Matches((Block $r 'refs'), '\[(\d+)\]\s*=\s*"([^"]*)"')) { $refs[[int]$m.Groups[1].Value] = $m.Groups[2].Value }
function Base($npc) {
    $h = @{}; $q = @{}
    if (-not $cre.ContainsKey($npc)) { return @($h, $q) }
    foreach ($p in $cre[$npc].Split(';')) {
        if ($p.StartsWith('R')) {
            $x = $p.Substring(1).Split(':'); $rf = [int]$x[0]
            if ($refs.ContainsKey($rf)) {
                $lp = [double]::Parse($x[1], $inv) / 100; $kk = [int]$x[2]
                foreach ($y0 in $refs[$rf].Split(';')) {
                    $y = $y0.Split(':'); if ($y.Count -lt 3) { continue }
                    $it = [int]$y[0]; $v = $lp * (1 - [math]::Pow(1 - [double]::Parse($y[2], $inv) / 100, $kk))
                    $h[$it] = 1 - (1 - [double]($h[$it])) * (1 - $v)
                }
            }
        } else {
            $y = $p.Split(':'); if ($y.Count -lt 3) { continue }
            $it = [int]$y[0]; $h[$it] = 1 - (1 - [double]($h[$it])) * (1 - [double]::Parse($y[2], $inv) / 100)
            if ($y.Count -gt 3 -and $y[3].Contains('Q')) { $q[$it] = 1 }
        }
    }
    return @($h, $q)
}
# --- forever-db (light) and Polestar, only the creatures the player met
$fdb = @{}
foreach ($f in Get-ChildItem (Join-Path $Ad 'ForeverDB') -Filter 'ForeverDB*.lua') {
    $cur = ''
    foreach ($l in [IO.File]::ReadLines($f.FullName, $enc)) {
        if ($l -match 'local t = D\.(\w+)') { $cur = $Matches[1]; continue }
        if ($l.StartsWith('end)()')) { $cur = ''; continue }
        if ($cur -ne 'drop' -or -not $l.StartsWith('t[')) { continue }
        $a = $l.IndexOf(']={'); $it = [int]$l.Substring(2, $a - 2); $v = $l.Substring($a + 3).TrimEnd().TrimEnd('}').Split(',')
        for ($z = 0; $z + 1 -lt $v.Count; $z += 2) {
            $np = 0; $pv = 0
            if ([int]::TryParse($v[$z], [ref]$np) -and $own.ContainsKey($np)) {
                [void][int]::TryParse($v[$z + 1], [ref]$pv)
                if (-not $fdb.ContainsKey($np)) { $fdb[$np] = @{} }
                $fdb[$np][$it] = $pv / 10000
            }
        }
    }
}
$pol = @{}
foreach ($f in Get-ChildItem (Join-Path $Ad 'Polestar_Codex') -Filter '*.lua' | Where-Object { $_.Name -match '^(Items|Recipes|Mounts|Pets)' }) {
    $t = [IO.File]::ReadAllText($f.FullName, $enc)
    foreach ($m in [regex]::Matches($t, '\\n(\d+)\\t([^\\]*)')) {
        foreach ($dd in [regex]::Matches($m.Groups[2].Value, '(?<=[;|])d(\d+)(?:,(\d+(?:\.\d+)?))?')) {
            $np = [int]$dd.Groups[1].Value
            if ($own.ContainsKey($np)) {
                if (-not $pol.ContainsKey($np)) { $pol[$np] = @{} }
                $p = 0.0; if ($dd.Groups[2].Success) { $p = [double]::Parse($dd.Groups[2].Value, $inv) / 100 }
                $pol[$np][[int]$m.Groups[1].Value] = $p
            }
        }
    }
}
# --- the marks
function LL($k, $n, $p) { $p = [math]::Max(0.0003, [math]::Min(0.9997, $p)); $k * [math]::Log($p) + ($n - $k) * [math]::Log(1 - $p) }
$res = @{}; $seen = 0; $cov = @{ base = 0; fdb = 0; pol = 0; any = 0 }
$pairBF = @(0, 0.0, 0.0, 0.0); $pairBP = @(0, 0.0, 0.0, 0.0); $pairFP = @(0, 0.0, 0.0, 0.0)
$tot = @{ obs = 0.0; base = 0.0; fdb = 0.0; pol = 0.0; n = 0 }
$big = @()
foreach ($np in $own.Keys) {
    $o = $own[$np]; $n = $o.n; if ($n -lt 1) { continue }
    $b = Base $np; $bh = $b[0]; $bq = $b[1]
    $fh = if ($fdb.ContainsKey($np)) { $fdb[$np] } else { @{} }
    $ph = if ($pol.ContainsKey($np)) { $pol[$np] } else { @{} }
    foreach ($it in $o.items.Keys) {
        $seen += 1
        if ($bh.ContainsKey($it)) { $cov.base++ }
        if ($fh.ContainsKey($it)) { $cov.fdb++ }
        if ($ph.ContainsKey($it)) { $cov.pol++ }
        if ($bh.ContainsKey($it) -or $fh.ContainsKey($it) -or $ph.ContainsKey($it)) { $cov.any++ }
    }
    if ($n -lt 5) { continue }
    $ids = @{}; foreach ($x in @($bh.Keys) + @($fh.Keys) + @($ph.Keys)) { $ids[$x] = 1 }
    foreach ($it in $ids.Keys) {
        if ($bq.ContainsKey($it)) { continue }
        $k = [int]$o.items[$it]; if ($k -gt $n) { $k = $n }
        $pb = [double]($bh[$it]); $pf = [double]($fh[$it]); $pp = [double]($ph[$it])
        if ([math]::Max($pb, [math]::Max($pf, $pp)) -lt 0.01 -and $k -eq 0) { continue }
        if ($pb -gt 0 -and $pf -gt 0) { $pairBF[0]++; $pairBF[1] += LL $k $n $pb; $pairBF[2] += LL $k $n $pf; $pairBF[3] += LL $k $n ([math]::Sqrt($pb * $pf)) }
        if ($pb -gt 0 -and $pp -gt 0) { $pairBP[0]++; $pairBP[1] += LL $k $n $pb; $pairBP[2] += LL $k $n $pp; $pairBP[3] += LL $k $n ([math]::Sqrt($pb * $pp)) }
        if ($pf -gt 0 -and $pp -gt 0) { $pairFP[0]++; $pairFP[1] += LL $k $n $pf; $pairFP[2] += LL $k $n $pp }
        if ($pb -gt 0 -and $pf -gt 0 -and $pp -gt 0) { $tot.n++; $tot.obs += $k; $tot.base += $n * $pb; $tot.fdb += $n * $pf; $tot.pol += $n * $pp }
        # far apart, with enough kills to tell
        if ($n -ge 15 -and $pb -gt 0) {
            foreach ($alt in @(@('fdb', $pf), @('pol', $pp))) {
                if ($alt[1] -gt 0) {
                    $diff = (LL $k $n $alt[1]) - (LL $k $n $pb)
                    if ([math]::Abs($diff) -gt 3) { $big += [pscustomobject]@{ src = $alt[0]; npc = $np; item = $it; n = $n; k = $k; base = [math]::Round(100 * $pb, 2); other = [math]::Round(100 * $alt[1], 2); gain = [math]::Round($diff, 1) } }
                }
            }
        }
    }
}
"observed creature-item pairs: $seen | listed by base $($cov.base), forever-db $($cov.fdb), Polestar $($cov.pol), at least one $($cov.any)"
"log-likelihood on pairs both know (higher = closer to what the player really looted):"
"  base vs forever-db : $($pairBF[0]) pairs, base $([math]::Round($pairBF[1],1)), forever-db $([math]::Round($pairBF[2],1)), both averaged $([math]::Round($pairBF[3],1))"
"  base vs Polestar   : $($pairBP[0]) pairs, base $([math]::Round($pairBP[1],1)), Polestar $([math]::Round($pairBP[2],1)), both averaged $([math]::Round($pairBP[3],1))"
"  forever-db vs Polestar : $($pairFP[0]) pairs, forever-db $([math]::Round($pairFP[1],1)), Polestar $([math]::Round($pairFP[2],1))"
"drops expected vs seen on the pairs all three know ($($tot.n)): seen $($tot.obs), base $([math]::Round($tot.base)), forever-db $([math]::Round($tot.fdb)), Polestar $([math]::Round($tot.pol))"
"clear disagreements (15 kills or more): $($big.Count); better than base: fdb $(@($big | Where-Object { $_.src -eq 'fdb' -and $_.gain -gt 0 }).Count), pol $(@($big | Where-Object { $_.src -eq 'pol' -and $_.gain -gt 0 }).Count); worse: fdb $(@($big | Where-Object { $_.src -eq 'fdb' -and $_.gain -lt 0 }).Count), pol $(@($big | Where-Object { $_.src -eq 'pol' -and $_.gain -lt 0 }).Count)"
$big | Sort-Object { -[math]::Abs($_.gain) } | Select-Object -First 24 | Format-Table -AutoSize | Out-String -Width 160
