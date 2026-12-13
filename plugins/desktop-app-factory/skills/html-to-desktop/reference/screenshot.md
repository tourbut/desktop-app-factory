# screenshot.ps1

Save the block below as `screenshot.ps1` in the tools folder (see SKILL.md step 0). It starts the built exe, waits for the window, saves the window as a PNG, and closes the app (unless `-Keep`). No extra installs and no network.

Usage:

```powershell
powershell -ExecutionPolicy Bypass -File "<tools folder>\screenshot.ps1" -Exe "<project folder>\build\bin\<slug>.exe" -Png "<output>.png" [-WaitSec 4] [-Keep]
```

```powershell
# Starts an app exe and saves its window as a PNG. Uses only built-in Windows .NET (System.Drawing) and user32.
# ASCII only, so Windows PowerShell 5.1 reads it without a BOM. Without -Keep the app is closed afterwards.
param(
  [Parameter(Mandatory)][string]$exe,
  [Parameter(Mandatory)][string]$png,
  [int]$waitSec = 4,
  [switch]$keep
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8 # keeps non-ASCII output readable through other shells
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Win {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
}
'@
[Win]::SetProcessDPIAware() | Out-Null # without it only part of the window is captured on high-DPI screens

$p = Start-Process -FilePath (Resolve-Path $exe).Path -PassThru
try {
  $deadline = (Get-Date).AddSeconds(30)
  do { Start-Sleep -Milliseconds 300; $p.Refresh() } until ($p.MainWindowHandle -ne 0 -or $p.HasExited -or (Get-Date) -gt $deadline)
  if ($p.MainWindowHandle -eq 0) { throw 'App window not found (it exited, or did not appear within 30 seconds).' }
  Start-Sleep -Seconds $waitSec # time for WebView2 to draw the page

  $r = New-Object Win+RECT
  [Win]::GetWindowRect($p.MainWindowHandle, [ref]$r) | Out-Null
  $bmp = New-Object System.Drawing.Bitmap ($r.R - $r.L), ($r.B - $r.T)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $hdc = $g.GetHdc()
  # 2 = PW_RENDERFULLCONTENT: captures WebView2 (DirectComposition) content even when other windows cover it.
  $ok = [Win]::PrintWindow($p.MainWindowHandle, $hdc, 2)
  $g.ReleaseHdc($hdc); $g.Dispose()
  if (-not $ok) { throw 'PrintWindow failed' }
  # The window rect includes invisible resize borders that come out black. Crop to the visible area (DWMWA_EXTENDED_FRAME_BOUNDS=9).
  $v = New-Object Win+RECT
  if ([Win]::DwmGetWindowAttribute($p.MainWindowHandle, 9, [ref]$v, 16) -eq 0) {
    $crop = New-Object System.Drawing.Rectangle ($v.L - $r.L), ($v.T - $r.T), ($v.R - $v.L), ($v.B - $v.T)
    $full = $bmp; $bmp = $full.Clone($crop, $full.PixelFormat); $full.Dispose()
  }
  $bmp.Save([IO.Path]::GetFullPath($png), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
  Write-Host "OK: $png (pid=$($p.Id))"
} finally {
  if (-not $keep -and -not $p.HasExited) { Stop-Process -Id $p.Id }
}
```
