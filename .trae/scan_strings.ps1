param([string]$File, [string]$Needle, [int]$Context = 160, [int]$Max = 20)

$bytes = [IO.File]::ReadAllBytes($File)
$pat = [Text.Encoding]::ASCII.GetBytes($Needle)
$n = $bytes.Length
$m = $pat.Length
$hits = 0
$idx = 0
while ($idx -lt $n - $m -and $hits -lt $Max) {
    $found = -1
    # naive scan with span compare
    for ($i = $idx; $i -lt $n - $m; $i++) {
        if ($bytes[$i] -eq $pat[0]) {
            $ok = $true
            for ($j = 1; $j -lt $m; $j++) {
                if ($bytes[$i + $j] -ne $pat[$j]) { $ok = $false; break }
            }
            if ($ok) { $found = $i; break }
        }
    }
    if ($found -lt 0) { break }
    $start = [Math]::Max(0, $found - $Context)
    $end = [Math]::Min($n - 1, $found + $Context)
    $seg = New-Object byte[] ($end - $start + 1)
    [Array]::Copy($bytes, $start, $seg, 0, $seg.Length)
    $sb = New-Object System.Text.StringBuilder
    foreach ($b in $seg) {
        if ($b -ge 32 -and $b -lt 127) { [void]$sb.Append([char]$b) } else { [void]$sb.Append('.') }
    }
    "--- hit at $found ---"
    $sb.ToString()
    $hits++
    $idx = $found + $m
}
"total hits shown: $hits"
