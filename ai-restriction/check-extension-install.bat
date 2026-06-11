@echo off

setlocal EnableExtensions

cd /d "%~dp0"



set "EXT_ID=epjcaocbepklifgeifbbcfnagiilgche"

set "UNPACKED=C:\ProgramData\EAC-BrowserRestriction\google-serp-cleanup-unpacked"

set "SHORTCUT=C:\ProgramData\Microsoft\Windows\Start Menu\Programs\EAC Training Microsoft Edge.lnk"



echo.

echo EAC Training Extension - Install Diagnostics

echo ============================================

echo.



powershell -NoProfile -ExecutionPolicy Bypass -Command ^

  "$extId='%EXT_ID%'; $unpacked='%UNPACKED%'; $shortcut='%SHORTCUT%'; function Ok($m){ Write-Host ('[OK] ' + $m) -ForegroundColor Green }; function Ng($m){ Write-Host ('[NG] ' + $m) -ForegroundColor Red }; if(Test-Path (Join-Path $unpacked 'manifest.json')){ Ok 'Unpacked extension folder exists' } else { Ng 'Unpacked extension folder missing (run apply.bat)' }; foreach($base in @('HKLM:\SOFTWARE\Microsoft\Edge\Extensions','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Edge\Extensions')){ $p=Join-Path $base $extId; if(Test-Path $p){ $props=Get-ItemProperty $p; Ok ('Registry external extension: ' + $base); Write-Host ('     path=' + $props.path); Write-Host ('     version=' + $props.version) } else { Ng ('Registry external extension missing: ' + $base) } }; $edge='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; $settings=(Get-ItemProperty $edge -Name ExtensionSettings -EA SilentlyContinue).ExtensionSettings; if($settings -match 'force_installed'){ Ng 'ExtensionSettings still uses force_installed (re-run apply.bat)' } elseif($settings -match $extId){ Ok 'ExtensionSettings allows training extension ID' } else { Ng 'ExtensionSettings does not allow training extension ID' }; if(Test-Path $edge\ExtensionInstallBlocklist){ Ng 'ExtensionInstallBlocklist is set (blocks --load-extension)' } else { Ok 'ExtensionInstallBlocklist is empty' }; $dev=(Get-ItemProperty $edge -EA SilentlyContinue).ExtensionDeveloperModeSettings; if($dev -eq 0){ Ok 'ExtensionDeveloperModeSettings=0 (developer mode allowed)' } else { Ng ('ExtensionDeveloperModeSettings=' + $dev + ' (should be 0)') }; if(Test-Path $shortcut){ $s=(New-Object -ComObject WScript.Shell).CreateShortcut($shortcut); Ok 'Training shortcut exists'; Write-Host ('     args=' + $s.Arguments) } else { Ng 'Training shortcut missing' }; try { $r=Invoke-WebRequest -Uri 'http://127.0.0.1:17890/updates.xml' -UseBasicParsing -TimeoutSec 5; if($r.StatusCode -eq 200){ Ok 'Update host responds' } } catch { Write-Host '[--] Update host not responding (optional)' -ForegroundColor Yellow }"



echo.

echo Next:

echo   1. Fully quit Edge, then start "EAC Training Microsoft Edge" from Start Menu

echo   2. Open edge://extensions in that window

echo   3. Do NOT use the normal Edge taskbar icon

echo.

pause

endlocal

