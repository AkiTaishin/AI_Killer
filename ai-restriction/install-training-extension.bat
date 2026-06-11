@echo off

setlocal EnableExtensions

cd /d "%~dp0"



set "EXT=C:\ProgramData\EAC-BrowserRestriction\google-serp-cleanup-unpacked"

set "PROFILE=C:\ProgramData\EAC-BrowserRestriction\edge-training-profile"



echo.

echo EAC Training Extension - Load Helper (Microsoft Edge)

echo =======================================================

echo.



if not exist "%EXT%\manifest.json" (

    echo [NG] Unpacked extension not found. Run apply.bat first.

    echo.

    pause

    exit /b 1

)



echo Tip: If the extension is still missing, run check-extension-install.bat first.

echo.



set "EDGE_X86=%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"

set "EDGE_X64=%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"



set "LOADED=0"

if exist "%EDGE_X86%" (

    start "" "%EDGE_X86%" --user-data-dir="%PROFILE%" --load-extension="%EXT%" edge://extensions

    set "LOADED=1"

)

if exist "%EDGE_X64%" (

    start "" "%EDGE_X64%" --user-data-dir="%PROFILE%" --load-extension="%EXT%" edge://extensions

    set "LOADED=1"

)



if "%LOADED%"=="0" (

    echo [NG] Microsoft Edge was not found.

    echo.

    pause

    exit /b 1

)



echo [OK] Opened edge://extensions in the training profile.

echo.

echo Confirm "EAC Training Google SERP Cleanup" is listed and enabled.

echo.

echo Daily use:

echo   Start Menu -^> EAC Training Microsoft Edge

echo   (Do NOT use the normal Edge icon on the taskbar)

echo.

pause

endlocal

