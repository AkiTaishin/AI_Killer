@echo off

setlocal EnableExtensions

echo.

echo Microsoft Edge extension policy check

echo =====================================

echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^

  "$edge='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Write-Host '[Edge]'; foreach($sub in @('ExtensionSettings','ExtensionInstallForcelist','ExtensionInstallBlocklist','ExtensionInstallAllowlist','ExtensionInstallSources','ExtensionInstallTypeBlocklist')){ $p=Join-Path $edge $sub; if(Test-Path $p){ if($sub -eq 'ExtensionSettings'){ (Get-ItemProperty $edge -Name ExtensionSettings -EA SilentlyContinue).ExtensionSettings } else { Get-ChildItem $p | ForEach-Object { $_.PSChildName + '=' + (Get-ItemProperty $_.PSPath).'(default)' } } } }; $root=Get-ItemProperty $edge -EA SilentlyContinue; if($root.BlockExternalExtensions -ne $null){ 'BlockExternalExtensions=' + $root.BlockExternalExtensions }; if($root.DeveloperToolsAvailability -ne $null){ 'DeveloperToolsAvailability=' + $root.DeveloperToolsAvailability }; if($root.ExtensionDeveloperModeSettings -ne $null){ 'ExtensionDeveloperModeSettings=' + $root.ExtensionDeveloperModeSettings }; Write-Host ''; Write-Host 'Expected: training ID allowed, no force_installed, no blocklist, sources=127.0.0.1:17890'"

echo.

pause

endlocal

