@echo off
setlocal EnableExtensions
rem Ten Thousand Daos - debug terminal (Windows cmd / double-click).
rem Defaults to the Godot editor console whenever automation flags (--json, --stay-open, --repl, --batch-stdin,
rem --cmd, --commands) are passed or export_presets.cfg is absent (avoids 60s release-export stalls in worktrees).
rem For interactive human sessions with export_presets.cfg present (or explicit --release), runs the RELEASE build
rem (build\bench\combat_bench.console.exe --terminal), re-exporting only when src\, assets\data\ or project.godot changed.
rem   set DEBUG_TERMINAL_EDITOR=1   always run in the editor console binary
rem   debug-terminal.bat --release  explicitly opt into the release bench build
rem Override the editor path with:  set GODOT_CONSOLE=C:\path\to\Godot_v4.7.1-stable_win64_console.exe
rem DeepSeek: set DEEPSEEK_API_KEY=sk-...   (or type "llm key sk-..." inside the terminal)

chcp 65001 >nul
set "ROOT=%~dp0.."
if "%GODOT_CONSOLE%"=="" set "GODOT_CONSOLE=C:\Godot\Godot_v4.7.1-stable_win64_console.exe"
if not exist "%GODOT_CONSOLE%" (
  echo Godot console build not found at "%GODOT_CONSOLE%".
  echo Set GODOT_CONSOLE to your Godot_v4.7.1-stable_win64_console.exe and retry.
  pause
  exit /b 1
)

set "GODOT_EXTRA="
set "USE_EDITOR=0"
set "FORCE_RELEASE=0"
if "%DEBUG_TERMINAL_EDITOR%"=="1" set "USE_EDITOR=1"
if not exist "%ROOT%\export_presets.cfg" set "USE_EDITOR=1"

call :scan_args %*

if "%FORCE_RELEASE%"=="1" (
  if not "%DEBUG_TERMINAL_EDITOR%"=="1" (
    if exist "%ROOT%\export_presets.cfg" set "USE_EDITOR=0"
  )
)

if "%USE_EDITOR%"=="1" goto editor
set "BENCH=%ROOT%\build\bench\combat_bench.console.exe"
powershell -NoProfile -Command "$r = '%ROOT%'; $p = Join-Path $r 'build\bench\combat_bench.pck'; $e = Join-Path $r 'build\bench\combat_bench.console.exe'; if (-not (Test-Path $p) -or -not (Test-Path $e)) { exit 1 }; $t = (Get-Item $p).LastWriteTime; $n = Get-ChildItem -Recurse -File (Join-Path $r 'src'), (Join-Path $r 'assets\data') | Where-Object { $_.LastWriteTime -gt $t } | Select-Object -First 1; if ($n -or (Get-Item (Join-Path $r 'project.godot')).LastWriteTime -gt $t) { exit 1 }; exit 0"
if errorlevel 1 (
  echo Building the release terminal ^(about a minute, only after code or data changed^)... 1>&2
  "%GODOT_CONSOLE%" --headless --path "%ROOT%" --export-release "Windows Combat Bench" "%ROOT%\build\bench\combat_bench.exe" >nul 2>&1
)
if not exist "%BENCH%" (
  echo The release export failed ^(are the Godot 4.7.1 export templates installed?^); using the editor binary. 1>&2
  goto editor
)
if "%FORCE_RELEASE%"=="1" (
  "%BENCH%" --headless %GODOT_EXTRA% -- --terminal %PASS_ARGS%
) else (
  "%BENCH%" --headless %GODOT_EXTRA% -- --terminal %*
)
exit /b %errorlevel%

:editor
if "%FORCE_RELEASE%"=="1" (
  "%GODOT_CONSOLE%" --headless %GODOT_EXTRA% --path "%ROOT%" -s res://src/debug_terminal/terminal_main.gd -- %PASS_ARGS%
) else (
  "%GODOT_CONSOLE%" --headless %GODOT_EXTRA% --path "%ROOT%" -s res://src/debug_terminal/terminal_main.gd -- %*
)
exit /b %errorlevel%

:scan_args
set "PASS_ARGS="
:scan_loop
if "%~1"=="" goto :eof
set "CUR=%~1"
if "%CUR%"=="--release" (
  set "FORCE_RELEASE=1"
  shift
  goto scan_loop
)
if "%CUR%"=="--json" set "GODOT_EXTRA=--no-header"
if "%CUR%"=="--json" set "USE_EDITOR=1"
if "%CUR%"=="--stay-open" set "GODOT_EXTRA=--no-header"
if "%CUR%"=="--stay-open" set "USE_EDITOR=1"
if "%CUR%"=="--repl" set "GODOT_EXTRA=--no-header"
if "%CUR%"=="--repl" set "USE_EDITOR=1"
if "%CUR%"=="--batch-stdin" set "GODOT_EXTRA=--no-header"
if "%CUR%"=="--batch-stdin" set "USE_EDITOR=1"
if "%CUR%"=="--cmd" set "USE_EDITOR=1"
if "%CUR:~0,6%"=="--cmd=" set "USE_EDITOR=1"
if "%CUR%"=="--commands" set "USE_EDITOR=1"
if "%CUR:~0,11%"=="--commands=" set "USE_EDITOR=1"
set "PASS_ARGS=%PASS_ARGS% %1"
shift
goto scan_loop
