param([string]$Addon,[string]$Orig,[string]$Bench)
$l = New-Object System.Net.HttpListener
$l.Prefixes.Add('http://localhost:8765/')
$l.Start()
Write-Host 'listening on 8765'
$roots = @{ addon = $Addon; orig = $Orig; bench = $Bench }
while ($l.IsListening) {
  $c = $l.GetContext()
  try {
    $p = [Uri]::UnescapeDataString($c.Request.Url.AbsolutePath).Trim('/')
    if ($p -eq '') { $p = 'bench/index.html' }
    $i = $p.IndexOf('/')
    $root = $roots[$p.Substring(0, $i)]
    $f = [IO.Path]::GetFullPath((Join-Path $root $p.Substring($i + 1)))
    if (-not $f.StartsWith($root) -or -not (Test-Path $f -PathType Leaf)) { $c.Response.StatusCode = 404 }
    else {
      $b = [IO.File]::ReadAllBytes($f)
      $t = 'text/plain; charset=utf-8'; if ($f.EndsWith('.html')) { $t = 'text/html; charset=utf-8' }
      $c.Response.ContentType = $t
      $c.Response.Headers.Add('Cache-Control', 'no-store')
      $c.Response.OutputStream.Write($b, 0, $b.Length)
    }
  } catch { $c.Response.StatusCode = 500 }
  $c.Response.Close()
}
