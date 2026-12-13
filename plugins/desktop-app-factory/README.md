# desktop-app-factory

[한국어](README.ko.md)

A Claude Code plugin that turns a simple HTML/CSS/JS page into a Windows desktop app (`.exe`, optionally an NSIS installer) with [Wails v2](https://wails.io). Claude first checks the build environment, wraps your HTML folder in a Wails project, builds it, and takes a screenshot of the app window to check the result. No Rust, Visual Studio C++ build tools, or Node.js are needed.

The plugin never installs software on its own. If Go, the Wails CLI, or WebView2 is missing, it tells you what is missing and points you to the commands below, which you run yourself.

## Install

```
/plugin marketplace add tourbut/desktop-app-factory
/plugin install desktop-app-factory@desktop-app-factory
```

## Prerequisites

Windows 10/11 (x64). Claude checks these first with `check-env.ps1` (see below). It only reads versions and the registry, and prints `READY` or `MISSING: ...`. Install whatever is missing yourself, then open a new terminal and check again:

| Item | Required | How to install (run it yourself) |
|---|---|---|
| Go 1.26 or later | yes | `winget install --id GoLang.Go -e --version 1.26.7`, or the zip/MSI from https://go.dev/dl/ |
| Wails CLI v2.17.1 | yes | `go install github.com/wailsapp/wails/v2/cmd/wails@v2.17.1` (installs to the `bin` folder under `go env GOPATH`, which must be on `PATH`) |
| WebView2 Runtime | yes (built into Windows 11) | Evergreen installer from https://developer.microsoft.com/microsoft-edge/webview2/ |
| NSIS 3.x | only for an installer (`wails build -nsis`) | `winget install --id NSIS.NSIS -e --version 3.13`, or https://nsis.sourceforge.io/Download |

## Usage

```
/desktop-app-factory:html-to-desktop ./my-page
```

Or just ask: "Make the HTML in the my-page folder into a desktop app."

Flow: check the environment (if something is missing, Claude shows what and how to install it) → check the input → (optional) design polish → generate the project → `wails build` → screenshot the app window → (optional) `wails build -nsis` installer.

The generated project embeds the HTML folder (`web/`) into the exe with Go `embed`; there is no npm build step. Public methods of the `App` struct in `app.go` can be called from HTML as `window.go.main.App.<Method>()`, for example to read and write local files. See step 3 of `skills/html-to-desktop/SKILL.md`.

### Examples

[`examples/memo/`](https://github.com/tourbut/desktop-app-factory/tree/main/examples/memo) in the repository is a plain to-do list page that saves with `SaveText`/`LoadText`. [`examples/memo-designed/`](https://github.com/tourbut/desktop-app-factory/tree/main/examples/memo-designed) is the same page after the design polish step.

| Packaging only | After design polish |
|---|---|
| ![Packaging only](https://raw.githubusercontent.com/tourbut/desktop-app-factory/main/examples/screenshots/memo-before.png) | ![After design polish](https://raw.githubusercontent.com/tourbut/desktop-app-factory/main/examples/screenshots/memo-after.png) |

## What the plugin runs, sends, and fetches

The plugin ships no executable files. Its PowerShell scripts and the Go project template are code blocks in `skills/html-to-desktop/reference/*.md`. Before the first step, Claude writes them as files into a tools folder you can see (by default `daf-tools/` next to your HTML folder) and runs them from there. You can delete that folder when you are done.

Everything runs locally on your PC. The plugin collects no telemetry and sends nothing to its author or to any other service.

| Step | What runs | Network |
|---|---|---|
| Environment check (`check-env.ps1`) | `go version`, `wails version`, reads the WebView2 registry key, looks for `makensis` | none |
| Project generation (`scaffold.ps1`) | copies your HTML folder and the template into the output folder, then runs `go mod tidy` | downloads the Go modules pinned in the template `go.mod` (`github.com/wailsapp/wails/v2 v2.17.1` and its dependencies) from your Go module proxy (by default `proxy.golang.org`), verified by the Go checksum database |
| Build | `go test ./...`, `wails build` (optionally `-nsis`, `-devtools`) | Go module downloads only if not already in the module cache |
| Screen check (`screenshot.ps1`) | starts the built exe, saves its window as a PNG with built-in Windows .NET, then closes it | none |
| Input check | reads your HTML; adds `<meta charset="utf-8">` if missing | if your page uses CDN files and you ask for an offline app, Claude downloads those files from the URLs already in your HTML into `web/` |
| Design polish (optional) | edits files in the generated `web/` folder | none |

Data written by the plugin: the generated project folder you choose, and the PNG screenshots. Apps built from the template save their own data with `SaveText` in `AppData\Roaming\<app name>` of the Windows user; that folder is kept when the app is uninstalled.

The NSIS installer that `wails build -nsis` creates downloads the Microsoft WebView2 bootstrapper on the end user's PC during installation if WebView2 is missing there. If your HTML loads files from a CDN, the built app needs the internet too.

## Recommended companions

The design polish step works better with these design plugins. They are optional and are not installed by this plugin from the plugin directory. If you install from this repository's own marketplace (`/plugin marketplace add tourbut/desktop-app-factory`), they are installed with it.

| Plugin | Source | Use |
|---|---|---|
| `frontend-design` | [anthropics/claude-plugins-official](https://github.com/anthropics/claude-plugins-official/tree/main/plugins/frontend-design) | aesthetic direction, typography |
| `ui-ux-pro-max` | [nextlevelbuilder/ui-ux-pro-max-skill](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) | style, palette, and font pairing database |
| `impeccable` | [pbakaus/impeccable](https://github.com/pbakaus/impeccable) | critique / audit / polish |

## Contents

| File | Role |
|---|---|
| `skills/html-to-desktop/SKILL.md` | Workflow (environment check → input check → project generation → build → screen check) |
| `skills/html-to-desktop/reference/check-env.md` | `check-env.ps1`: checks Go, Wails CLI, WebView2, and with `-Nsis` NSIS. Check only; installs nothing |
| `skills/html-to-desktop/reference/scaffold.md` | `scaffold.ps1` and the project template (`go.mod`, `main.go`, `app.go` with sample Go methods, `app_test.go`, `wails.json`): wraps an HTML folder in a Wails v2 project and runs `go mod tidy` |
| `skills/html-to-desktop/reference/screenshot.md` | `screenshot.ps1`: starts the built exe and saves the app window as a PNG (built-in Windows .NET only) |

## Limitations

- Windows only. Builds Windows (amd64) exes on Windows. No macOS or Linux builds.
- Requires Wails v2.17.1 and Go 1.26 or later.
- The PC running the app needs the WebView2 Runtime (included in Windows 11 and most Windows 10 installs).
- A Korean (or other non-ASCII) app name becomes the exe name as is (`한글 메모장.exe`). Change it with `-Slug`.
- No code signing, UPX compression, or auto-update. An unsigned exe may show a SmartScreen warning on first run ("More info" → "Run anyway").
- The screen check is a screenshot only. No click/typing automation or console log capture (for the console, build with `wails build -devtools` and press Ctrl+Shift+F12).

## Troubleshooting

See "문제 해결" in `skills/html-to-desktop/SKILL.md`. Common ones:

- `wails` not found: the `bin` folder under `go env GOPATH` is not on `PATH`. Open a new terminal.
- Garbled Korean text: the HTML has no `<meta charset="utf-8">`.
- `window.go is undefined`: the HTML was opened directly in a browser. Go calls work only inside the built app.
- `go mod tidy` fails: check the internet connection or your company's Go module proxy setting.

## License

MIT. See [LICENSE](LICENSE).
