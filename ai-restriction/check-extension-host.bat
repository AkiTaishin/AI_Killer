@echo off
setlocal EnableExtensions
cd /d "%~dp0"

echo.
echo EAC Extension Update Host - Health Check
echo ========================================
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ok = $false; try { $r = Invoke-WebRequest -Uri 'http://127.0.0.1:17890/updates.xml' -UseBasicParsing -TimeoutSec 5; if ($r.StatusCode -eq 200) { $ok = $true } } catch {}; if ($ok) { Write-Host '[OK] http://127.0.0.1:17890/updates.xml is responding' -ForegroundColor Green } else { Write-Host '[NG] Update host is not responding' -ForegroundColor Red }; $log = 'C:\ProgramData\EAC-BrowserRestriction\host.log'; if (Test-Path $log) { Write-Host ''; Write-Host 'Recent log:'; Get-Content $log -Tail 5 } else { Write-Host ''; Write-Host 'Log file not found:' $log }; $task = Get-ScheduledTask -TaskName 'EAC-BrowserRestriction-ExtensionHost' -ErrorAction SilentlyContinue; if ($task) { Write-Host ''; Write-Host ('Task state: ' + $task.State) } else { Write-Host ''; Write-Host 'Scheduled task not found.' -ForegroundColor Yellow }"

echo.
pause
endlocal
