# check-env.ps1

Save the block below as `check-env.ps1` in the tools folder (see SKILL.md step 0). It only checks. It downloads and installs nothing.

It prints one line per item, then `READY` or `MISSING: <items>` as the last line. Exit code 0 means ready, 1 means something is missing. With `-Nsis`, NSIS (needed only for an installer) counts as required.

```powershell
# Checks the Wails v2 build environment on Windows: Go, Wails CLI, WebView2, optional NSIS.
# Check only. Installs nothing. ASCII only, so Windows PowerShell 5.1 reads it without a BOM.
param([switch]$nsis)
$ErrorActionPreference = 'Stop'
$minGo = [version]'1.26.0' # go.mod of wails v2.17.1 requires it

function Has-Cmd($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

$missing = @()

$go = $null
if ((Has-Cmd 'go') -and ((go version) -match 'go(\d+\.\d+(\.\d+)?)')) { $go = [version]$matches[1] }
if ($go -and $go -ge $minGo) { Write-Host "[OK]      Go $go" }
elseif ($go) { $missing += 'go'; Write-Host "[OLD]     Go $go -> $minGo or later required" }
else { $missing += 'go'; Write-Host "[MISSING] Go $minGo or later" }

$w = $null
if (Has-Cmd 'wails') { $w = (wails version 2>$null | Select-Object -First 1) }
if ($w -match '^v2\.') { Write-Host "[OK]      Wails CLI $w" }
else { $missing += 'wails'; Write-Host '[MISSING] Wails CLI v2.17.1 (or its folder is not on PATH)' }

$wv = $null
foreach ($k in @(
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}',
    'HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}',
    'HKCU:\SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}')) {
  $v = (Get-ItemProperty $k -ErrorAction SilentlyContinue).pv
  if ($v -and $v -ne '0.0.0.0') { $wv = $v; break }
}
if ($wv) { Write-Host "[OK]      WebView2 $wv" } else { $missing += 'webview2'; Write-Host '[MISSING] WebView2 Runtime' }

if ((Has-Cmd 'makensis') -or (Test-Path 'C:\Program Files (x86)\NSIS\makensis.exe')) { Write-Host '[OK]      NSIS' }
elseif ($nsis) { $missing += 'nsis'; Write-Host '[MISSING] NSIS' }
else { Write-Host '[OPTIONAL] NSIS not found -> needed only for an installer (wails build -nsis)' }

if ($missing.Count -eq 0) { Write-Host 'READY'; exit 0 }
Write-Host 'How to install: see "Prerequisites" in the plugin README. Then open a new terminal and check again.'
Write-Host ('MISSING: ' + ($missing -join ' '))
exit 1
```
