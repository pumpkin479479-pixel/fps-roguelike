@echo off
rem Multiplayer test on one PC: left window = host, right window = guest.
rem In the host window walk to the gate and press E; the guest joins the run too.
set GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe
if not exist "%GODOT%" set GODOT=godot
cd /d "%~dp0.."
start "host" "%GODOT%" --path . --resolution 960x540 --position 0,60 -- --host --name=Host
timeout /t 2 /nobreak >nul
start "guest" "%GODOT%" --path . --resolution 960x540 --position 960,60 -- --join=127.0.0.1 --name=Guest
