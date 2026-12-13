# Wails v2 빌드 환경 점검 (Windows). 필요한 것: Go, Wails CLI, WebView2. 선택: NSIS(설치 파일).
# 사용: powershell -ExecutionPolicy Bypass -File setup-windows.ps1 [-Nsis]
# 점검만 한다. 아무것도 내려받거나 설치하지 않는다. 빠진 것의 설치 방법은 플러그인 README 의 "Prerequisites" 절에 있다.
# 항목별 상태를 출력하고 끝에 "MISSING: ..." 또는 "READY" 한 줄을 출력한다.
# -Nsis 를 주면 NSIS 도 필수로 본다.
param([switch]$Nsis)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8 # 없으면 Bash 등 다른 셸을 거칠 때 한글 출력이 깨진다
$MinGo = [version]'1.26.0' # wails v2.17.1 의 go.mod 요구 버전
$GoZipDir = "$env:LOCALAPPDATA\Programs\Go" # 관리자 권한 없이 zip 으로 설치했을 때의 위치 (README 참고)

function Refresh-Path {
  # 사용자 설치 Go 를 앞에 둔다. Machine PATH 의 오래된 Go 가 가리지 않게 한다.
  $env:Path = "$GoZipDir\bin;" +
              [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
              [Environment]::GetEnvironmentVariable('Path', 'User') + ';' +
              "$env:ProgramFiles\Go\bin;$env:USERPROFILE\go\bin;${env:ProgramFiles(x86)}\NSIS"
}

function Has-Cmd($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

function Go-Version {
  if (-not (Has-Cmd 'go')) { return $null }
  # "go version go1.26.0 windows/amd64"
  if ((go version) -match 'go(\d+\.\d+(\.\d+)?)') { return [version]$Matches[1] }
  return $null
}

function Wails-Version {
  if (-not (Has-Cmd 'wails')) { return $null }
  $v = (wails version 2>$null | Select-Object -First 1)
  if ($v -match '^v2\.') { return $v }
  return $null
}

function WebView2-Version {
  $keys = @(
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}',
    'HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}',
    'HKCU:\SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
  )
  foreach ($k in $keys) {
    $v = (Get-ItemProperty $k -ErrorAction SilentlyContinue).pv
    if ($v -and $v -ne '0.0.0.0') { return $v }
  }
  return $null
}

Write-Host '== 빌드 환경 점검 =='
Refresh-Path
$missing = @()
$go = Go-Version
if ($go -and $go -ge $MinGo) { Write-Host "[OK]   Go $go" }
else {
  $missing += 'go'
  Write-Host $(if ($go) { "[부족] Go $go -> $MinGo 이상 필요" } else { "[없음] Go -> $MinGo 이상 필요" })
}

$w = Wails-Version
if ($w) { Write-Host "[OK]   Wails CLI $w" } else { $missing += 'wails'; Write-Host '[없음] Wails CLI v2.17.1' }

$wv = WebView2-Version
if ($wv) { Write-Host "[OK]   WebView2 $wv" } else { $missing += 'webview2'; Write-Host '[없음] WebView2 런타임' }

if (Has-Cmd 'makensis') { Write-Host '[OK]   NSIS (설치 파일 만들기)' }
elseif ($Nsis) { $missing += 'nsis'; Write-Host '[없음] NSIS' }
else { Write-Host '[선택] NSIS 없음 -> 설치 파일(-nsis)을 만들 때만 필요' }

if ($missing.Count -eq 0) { Write-Host 'READY'; exit 0 }
Write-Host '설치 방법: 플러그인 README 의 "Prerequisites" 절. 설치 후 새 터미널에서 다시 점검한다.'
Write-Host ('MISSING: ' + ($missing -join ' '))
exit 1
