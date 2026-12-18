param(
    [string]$Exe,
    [string]$AppArgs = "",
    [string]$WorkingDir = "",
    [string]$Out = "$env:TEMP\shot.png",
    [int]$WaitSec = 15,
    [int]$Pid0 = 0
)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Win32 {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
"@

if ($Pid0 -ne 0) {
    $p = Get-Process -Id $Pid0 -ErrorAction SilentlyContinue
    if ($null -eq $p) { "Process $Pid0 not found"; exit 1 }
} else {
    if ($WorkingDir -eq "") { $WorkingDir = Split-Path $Exe }
    $p = Start-Process -FilePath $Exe -ArgumentList $AppArgs -WorkingDirectory $WorkingDir -PassThru
    Start-Sleep -Seconds $WaitSec
}

$p.Refresh()
$h = $p.MainWindowHandle
"PID=$($p.Id) Exited=$($p.HasExited) Handle=$h Title=$($p.MainWindowTitle)"

if ($h -ne [IntPtr]::Zero) {
    [Win32]::ShowWindow($h, 3) | Out-Null
    [Win32]::BringWindowToTop($h) | Out-Null
    [Win32]::SetForegroundWindow($h) | Out-Null
    Start-Sleep -Seconds 2
    $r = New-Object Win32+RECT
    [Win32]::GetWindowRect($h, [ref]$r) | Out-Null
    $w = $r.Right - $r.Left
    $hh = $r.Bottom - $r.Top
    "Rect=$($r.Left),$($r.Top),$w,$hh"
    $bmp = New-Object System.Drawing.Bitmap $w, $hh
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r.Left, $r.Top, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
    $bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    "Saved window shot: $Out"
} else {
    "No main window handle"
}
