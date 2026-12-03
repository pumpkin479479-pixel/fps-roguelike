@echo off
chcp 65001 >nul
rem 銃モデルをすべて作り直す(Windows)。画像は tools\blender\renders に出る(Git には入れない)。
setlocal
if "%BLENDER%"=="" set "BLENDER=C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
cd /d "%~dp0..\.."
"%BLENDER%" -b -P tools/blender/ak47.py -- --out assets/models/guns/ak47.glb --render tools/blender/renders
"%BLENDER%" -b -P tools/blender/revolver.py -- --out assets/models/guns/revolver357.glb --render tools/blender/renders
"%BLENDER%" -b -P tools/blender/smg9.py -- --out assets/models/guns/smg9.glb --render tools/blender/renders
"%BLENDER%" -b -P tools/blender/core_pistol.py -- --out assets/models/guns/core_pistol.glb --render tools/blender/renders
"%BLENDER%" -b -P tools/blender/core_revolver.py -- --out assets/models/guns/core_revolver.glb --render tools/blender/renders
endlocal
