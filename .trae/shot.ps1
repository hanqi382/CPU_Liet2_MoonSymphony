param(
    [string]$Exe,
    [string]$AppArgs = "",
    [string]$WorkingDir = "",
    [string]$Out = "$env:TEMP\shot.png",
    [int]$WaitSec = 15
)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

if ($WorkingDir -eq "") { $WorkingDir = Split-Path $Exe }
$p = Start-Process -FilePath $Exe -ArgumentList $AppArgs -WorkingDirectory $WorkingDir -PassThru
Start-Sleep -Seconds $WaitSec

$p.Refresh()
"PID=$($p.Id) Exited=$($p.HasExited) MainWindowTitle=$($p.MainWindowTitle)"

$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
"Saved: $Out"
