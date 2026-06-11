@echo off
setlocal EnableExtensions
cd /d "%~dp0"

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting administrator privileges...
    powershell -NoProfile -ExecutionPolicy Bypass -Command ^
      "Start-Process -FilePath 'cmd.exe' -ArgumentList '/c','\"\"%~f0\"\"' -WorkingDirectory '%~dp0' -Verb RunAs"
    exit /b %errorlevel%
)

echo.
echo Restoring browser AI restrictions...
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Restore-BrowserAIRestriction.ps1"
set "EXITCODE=%errorlevel%"

echo.
if not "%EXITCODE%"=="0" (
    echo Error occurred. Exit code: %EXITCODE%
    echo See restore-error.log for details.
) else (
    echo Completed successfully.
)
echo.
pause
endlocal
