# scaffold.ps1 and the Wails project template

Save each block below in the tools folder (see SKILL.md step 0) at the path in its heading, exactly as written. Save every file as UTF-8 without a BOM: `wails.json` fails to parse with a BOM.

```
<tools folder>/
  scaffold.ps1
  template/
    go.mod
    main.go
    app.go
    app_test.go
    wails.json
```

`scaffold.ps1` copies the HTML folder to `<Out>/web/`, copies `template/` into `<Out>` with the `{{...}}` placeholders filled in, writes `.gitignore`, and runs `go mod tidy`. `go mod tidy` downloads the Go modules that `go.mod` pins (`github.com/wailsapp/wails/v2 v2.17.1` and its dependencies) from the Go module proxy.

Usage:

```powershell
powershell -ExecutionPolicy Bypass -File "<tools folder>\scaffold.ps1" -Src "<html folder>" -Out "<project folder>" -Name "<app name>" [-Slug <exe name>] [-Title "<window title>"] [-Width 1024] [-Height 768]
```

## scaffold.ps1

```powershell
# Wraps an HTML folder in a Wails v2 project (Windows).
# ASCII only, so Windows PowerShell 5.1 reads it without a BOM.
param(
  [Parameter(Mandatory)][string]$src,
  [Parameter(Mandatory)][string]$out,
  [Parameter(Mandatory)][string]$name,
  [string]$title = $name,
  [string]$slug, # exe and data folder name (e.g. memo). Defaults to -Name
  [int]$width = 1024,
  [int]$height = 768
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8 # keeps non-ASCII output readable through other shells
$utf8 = New-Object System.Text.UTF8Encoding($false) # wails.json fails to parse with a BOM

$src = (Resolve-Path $src).Path
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($out)
$index = Join-Path $src 'index.html'
if (-not (Test-Path $index)) { throw "$index not found. Name the first page index.html." }
# Without a charset declaration WebView2 shows UTF-8 non-ASCII text garbled.
if ([IO.File]::ReadAllText($index) -notmatch '<meta[^>]+charset') { Write-Warning 'index.html has no <meta charset="utf-8">. Non-ASCII text may be garbled; add it to <head>.' }
if (Test-Path (Join-Path $out 'wails.json')) { throw "$out\wails.json already exists. Not overwriting." }

# exe file name and data folder name. Non-ASCII allowed; only characters Windows forbids in file names are removed.
$s = ($(if ($slug) { $slug } else { $name }) -replace '[\\/:*?"<>|\x00-\x1f]', '').Trim().TrimEnd('.')
if (-not $s) { $s = 'app' }
if ($s -match '^(con|prn|aux|nul|com\d|lpt\d)$') { $s += '-app' } # Windows reserved names

New-Item -ItemType Directory -Force (Join-Path $out 'web') | Out-Null
if ($src -ne (Join-Path $out 'web')) { Copy-Item -Recurse -Force (Join-Path $src '*') (Join-Path $out 'web') }

# Values go inside JSON/Go strings, so escape \ and ".
function Esc($v) { $v.Replace('\', '\\').Replace('"', '\"') }
$vars = @{ '{{SLUG}}' = $s; '{{NAME}}' = (Esc $name); '{{TITLE}}' = (Esc $title); '{{WIDTH}}' = "$width"; '{{HEIGHT}}' = "$height" }
$tpl = Join-Path $PSScriptRoot 'template'
foreach ($f in Get-ChildItem $tpl -File) {
  $text = [IO.File]::ReadAllText($f.FullName, $utf8)
  foreach ($k in $vars.Keys) { $text = $text.Replace($k, $vars[$k]) }
  [IO.File]::WriteAllText((Join-Path $out $f.Name), $text, $utf8)
}
[IO.File]::WriteAllText((Join-Path $out '.gitignore'), "build/bin/`nweb/wailsjs/`n", $utf8)

Push-Location $out
try {
  go mod tidy
  if ($LASTEXITCODE -ne 0) { throw 'go mod tidy failed (check the network or Go module proxy)' }
} finally { Pop-Location }
Write-Host "OK: $out (exe=$s.exe)"
```

## template/go.mod

```text
module desktopapp

go 1.26.0

require github.com/wailsapp/wails/v2 v2.17.1
```

## template/main.go

```go
package main

import (
	"embed"

	"github.com/wailsapp/wails/v2"
	"github.com/wailsapp/wails/v2/pkg/options"
	"github.com/wailsapp/wails/v2/pkg/options/assetserver"
)

// web/ 폴더(HTML/CSS/JS)를 exe 안에 넣는다. npm 빌드 단계는 없다.
//
//go:embed all:web
var assets embed.FS

func main() {
	app := NewApp("{{SLUG}}")

	err := wails.Run(&options.App{
		Title:     "{{TITLE}}",
		Width:     {{WIDTH}},
		Height:    {{HEIGHT}},
		MinWidth:  400,
		MinHeight: 300,
		AssetServer: &assetserver.Options{
			Assets: assets,
		},
		OnStartup: app.startup,
		// Bind 에 넣은 구조체의 공개 메서드를 HTML 에서 window.go.main.App.<메서드>() 로 부른다.
		Bind: []interface{}{
			app,
		},
	})
	if err != nil {
		println("Error:", err.Error())
	}
}
```

## template/app.go

```go
package main

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"regexp"
)

// App 의 공개(대문자로 시작하는) 메서드는 HTML 에서 Promise 로 부를 수 있다:
//
//	const text = await window.go.main.App.LoadText("memo.txt");
//	await window.go.main.App.SaveText("memo.txt", "내용");
//
// 메서드를 추가하려면 아래처럼 func (a *App) 이름(인자) (결과, error) 를 쓰고 다시 빌드한다.
// error 를 반환하면 JS 쪽 Promise 가 reject 된다.
type App struct {
	ctx     context.Context
	dataDir string
}

func NewApp(appID string) *App {
	base, err := os.UserConfigDir() // Windows: the user's AppData\Roaming folder
	if err != nil {
		base = "."
	}
	return &App{dataDir: filepath.Join(base, appID)}
}

func (a *App) startup(ctx context.Context) {
	a.ctx = ctx
}

// 파일 이름만 허용한다. 경로(.., \, /, 드라이브)를 막아 HTML 쪽 스크립트가 데이터 폴더 밖을 읽고 쓰지 못하게 한다.
var safeName = regexp.MustCompile(`^[\p{L}\p{N}_\-][\p{L}\p{N}_\-. ]{0,99}$`)

func (a *App) path(name string) (string, error) {
	if !safeName.MatchString(name) || name == "." || name == ".." {
		return "", errors.New("허용되지 않는 파일 이름: " + name)
	}
	return filepath.Join(a.dataDir, name), nil
}

// DataDir 는 SaveText/LoadText 가 쓰는 폴더 경로를 돌려준다.
func (a *App) DataDir() string {
	return a.dataDir
}

// SaveText 는 데이터 폴더의 name 파일에 content 를 UTF-8 로 쓴다.
func (a *App) SaveText(name, content string) error {
	p, err := a.path(name)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(a.dataDir, 0o755); err != nil {
		return err
	}
	return os.WriteFile(p, []byte(content), 0o644)
}

// LoadText 는 데이터 폴더의 name 파일을 읽는다. 파일이 없으면 빈 문자열을 돌려준다.
func (a *App) LoadText(name string) (string, error) {
	p, err := a.path(name)
	if err != nil {
		return "", err
	}
	b, err := os.ReadFile(p)
	if errors.Is(err, os.ErrNotExist) {
		return "", nil
	}
	return string(b), err
}
```

## template/app_test.go

```go
package main

import "testing"

func TestSaveLoadText(t *testing.T) {
	a := &App{dataDir: t.TempDir()}
	if err := a.SaveText("메모.txt", "안녕하세요"); err != nil {
		t.Fatal(err)
	}
	got, err := a.LoadText("메모.txt")
	if err != nil || got != "안녕하세요" {
		t.Fatalf("got %q, %v", got, err)
	}
	if got, err := a.LoadText("없음.txt"); err != nil || got != "" {
		t.Fatalf("missing file: got %q, %v", got, err)
	}
}

func TestRejectsPaths(t *testing.T) {
	a := &App{dataDir: t.TempDir()}
	for _, n := range []string{"", ".", "..", "../x.txt", `..\x.txt`, "a/b.txt", `a\b.txt`, `C:\x.txt`, ".hidden"} {
		if err := a.SaveText(n, "x"); err == nil {
			t.Errorf("SaveText(%q) 가 허용됨", n)
		}
	}
}
```

## template/wails.json

```json
{
  "$schema": "https://wails.io/schemas/config.v2.json",
  "name": "{{SLUG}}",
  "outputfilename": "{{SLUG}}",
  "frontend:dir": "web",
  "frontend:install": "",
  "frontend:build": "",
  "info": {
    "productName": "{{NAME}}",
    "productVersion": "1.0.0"
  }
}
```
