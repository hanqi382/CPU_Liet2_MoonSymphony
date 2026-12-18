param([string]$File, [long]$Start, [long]$Length)

$fs = [IO.File]::OpenRead($File)
$fs.Position = $Start
$buf = New-Object byte[] $Length
$fs.Read($buf, 0, $Length) | Out-Null
$fs.Close()

$sb = New-Object System.Text.StringBuilder
$runs = New-Object System.Collections.Generic.List[string]
foreach ($b in $buf) {
    if ($b -ge 32 -and $b -lt 127) { [void]$sb.Append([char]$b) }
    else {
        if ($sb.Length -ge 3) { $runs.Add($sb.ToString()) }
        [void]$sb.Clear()
    }
}
if ($sb.Length -ge 3) { $runs.Add($sb.ToString()) }
$runs | ForEach-Object { $_ }
