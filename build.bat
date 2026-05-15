@echo off
cd /d "%~dp0"
echo Compilando Claude Notifier...
py -3.13 -m PyInstaller ^
    --onefile ^
    --windowed ^
    --name "Claude Notifier" ^
    --add-data "notify-tokens.ps1;." ^
    tray.py
echo.
if exist "dist\Claude Notifier.exe" (
    echo Sucesso! Executavel em: dist\Claude Notifier.exe
) else (
    echo Falha na compilacao.
)
pause
