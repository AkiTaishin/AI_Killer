# Browser AI restriction apply script (UTF-8 BOM)
param()

$ErrorActionPreference = 'Stop'
$LogPath = Join-Path $PSScriptRoot 'apply-error.log'

function Write-Log {
    param([string]$Message)
    $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
}

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Set-DwordPolicy {
    param(
        [string]$Path,
        [string]$Name,
        [int]$Value
    )
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType DWord -Value $Value -Force | Out-Null
}

function Set-StringPolicy {
    param(
        [string]$Path,
        [string]$Name,
        [string]$Value
    )
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType String -Value $Value -Force | Out-Null
}

$script:ExtensionHostPort = 17890
$script:ExtensionHostUrl = "http://127.0.0.1:$($script:ExtensionHostPort)/"
$script:ExtensionDataPath = 'C:\ProgramData\EAC-BrowserRestriction'
$script:FakeMdmEnrollmentId = 'FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF'
$script:EdgeAddOnsUpdateUrl = 'https://edge.microsoft.com/extensionwebstorebase/v1/crx'
$script:ChromeWebStoreUpdateUrl = 'https://clients2.google.com/service/update2/crx'

function Get-ExtensionIdFromPublicKeyBase64 {
    param([string]$PublicKeyBase64)

    $keyBytes = [Convert]::FromBase64String($PublicKeyBase64)
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = $sha.ComputeHash($keyBytes)
    return -join ($hash[0..15] | ForEach-Object {
        '{0}{1}' -f [char]([int][char]'a' + ($_ -shr 4)), [char]([int][char]'a' + ($_ -band 0x0f))
    })
}

function Ensure-ExtensionPacked {
    $publishSrc = Join-Path $PSScriptRoot 'extension-publish'
    $crxPath = Join-Path $publishSrc 'google-serp-cleanup.crx'
    $metaPath = Join-Path $PSScriptRoot 'google-serp-cleanup\extension-key-meta.json'
    $meta = Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $expectedId = Get-ExtensionIdFromPublicKeyBase64 -PublicKeyBase64 ([string]$meta.PublicKeyBase64)

    if ([string]$meta.ExtensionId -ne $expectedId) {
        throw "extension-key-meta.json is inconsistent. Expected ExtensionId $expectedId."
    }

    Write-Host '  Packing extension...' -ForegroundColor DarkYellow
    $packScript = Join-Path $PSScriptRoot '_pack-extension.ps1'
    if (-not (Test-Path -LiteralPath $packScript)) {
        throw '_pack-extension.ps1 was not found.'
    }

    & $packScript
    if (-not (Test-Path -LiteralPath $crxPath)) {
        throw 'Failed to pack extension. Install Microsoft Edge, then run _pack-extension.ps1 manually.'
    }

    $updatesCheck = Get-Content -LiteralPath (Join-Path $publishSrc 'updates.xml') -Raw -Encoding UTF8
    if ($updatesCheck -notmatch "appid='$expectedId'") {
        throw "Packed extension metadata is invalid. Expected appid $expectedId."
    }
}

function Install-GoogleSerpCleanupExtension {
    Ensure-ExtensionPacked

    $publishSrc = Join-Path $PSScriptRoot 'extension-publish'
    $metaPath = Join-Path $PSScriptRoot 'google-serp-cleanup\extension-key-meta.json'
    $manifestPath = Join-Path $PSScriptRoot 'google-serp-cleanup\manifest.json'
    $hostScriptSrc = Join-Path $PSScriptRoot 'extension-update-host.ps1'
    $dest = $script:ExtensionDataPath

    if (-not (Test-Path -LiteralPath $publishSrc)) {
        throw 'extension-publish folder was not found. Run _pack-extension.ps1 first.'
    }

    $crxPath = Join-Path $publishSrc 'google-serp-cleanup.crx'
    if (-not (Test-Path -LiteralPath $crxPath)) {
        throw 'google-serp-cleanup.crx was not found. Run _pack-extension.ps1 first.'
    }

    if (-not (Test-Path -LiteralPath $hostScriptSrc)) {
        throw 'extension-update-host.ps1 was not found.'
    }

    if (-not (Test-Path -LiteralPath $metaPath)) {
        throw 'google-serp-cleanup\extension-key-meta.json was not found.'
    }

    if (-not (Test-Path -LiteralPath $dest)) {
        New-Item -ItemType Directory -Path $dest -Force | Out-Null
    }

    $taskName = 'EAC-BrowserRestriction-ExtensionHost'
    $existingTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($existingTask) {
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }

    Copy-Item -Path (Join-Path $publishSrc '*') -Destination $dest -Force
    Copy-Item -LiteralPath $hostScriptSrc -Destination (Join-Path $dest 'extension-update-host.ps1') -Force

    $meta = Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $extensionId = [string]$meta.ExtensionId
    if (-not $extensionId) {
        throw 'extension-key-meta.json is invalid.'
    }

    $version = '1.0.0'
    if (Test-Path -LiteralPath $manifestPath) {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($manifest.version) {
            $version = [string]$manifest.version
        }
    }

    $crxPathOnDisk = Join-Path $dest 'google-serp-cleanup.crx'
    $updatesPathOnDisk = Join-Path $dest 'updates.xml'
    $httpCrxFileUrl = "$($script:ExtensionHostUrl)google-serp-cleanup.crx"
    $httpUpdateFileUrl = "$($script:ExtensionHostUrl)updates.xml"
    $updatesXml = @"
<?xml version='1.0' encoding='UTF-8'?>
<gupdate xmlns='http://www.google.com/update2/response' protocol='2.0'>
  <app appid='$extensionId'>
    <updatecheck codebase='$httpCrxFileUrl' version='$version' />
  </app>
</gupdate>
"@
    Set-Content -LiteralPath $updatesPathOnDisk -Value $updatesXml -Encoding UTF8

    return @{
        Id            = $extensionId
        HttpUpdateUrl = $httpUpdateFileUrl
        HttpCrxUrl    = $httpCrxFileUrl
        Version       = $version
    }
}

function Register-ExtensionUpdateHost {
    $taskName = 'EAC-BrowserRestriction-ExtensionHost'
    $hostScriptDest = Join-Path $script:ExtensionDataPath 'extension-update-host.ps1'
    $urlAcl = $script:ExtensionHostUrl
    $runKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'

    if (-not (Test-Path -LiteralPath $hostScriptDest)) {
        throw 'extension-update-host.ps1 was not copied to ProgramData.'
    }

    $aclCheck = & netsh http show urlacl url=$urlAcl 2>&1 | Out-String
    if ($aclCheck -notmatch '127\.0\.0\.1') {
        & netsh http add urlacl url=$urlAcl user='NT AUTHORITY\SYSTEM' | Out-Null
        & netsh http add urlacl url=$urlAcl user='Everyone' | Out-Null
    }

    $existing = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($existing) {
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    }

    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$hostScriptDest`""
    $runValue = "`"$psExe`" $arguments"

    try {
        $action = New-ScheduledTaskAction -Execute $psExe -Argument $arguments
        $triggerStartup = New-ScheduledTaskTrigger -AtStartup
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest

        Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $triggerStartup -Settings $settings -Principal $principal -Force | Out-Null
        Start-ScheduledTask -TaskName $taskName -ErrorAction Stop
    }
    catch {
        Write-Host "  Warning: Scheduled task registration failed ($($_.Exception.Message)). Using startup Run key." -ForegroundColor Yellow
        New-ItemProperty -Path $runKey -Name $taskName -PropertyType String -Value $runValue -Force | Out-Null
        Start-Process -FilePath $psExe -ArgumentList $arguments -WindowStyle Hidden
    }

    Start-Sleep -Seconds 2
}

function Test-ExtensionUpdateHost {
    try {
        $response = Invoke-WebRequest -Uri "$($script:ExtensionHostUrl)updates.xml" -UseBasicParsing -TimeoutSec 5
        return $response.StatusCode -eq 200
    }
    catch {
        return $false
    }
}

function Enable-FakeMdmEnrollment {
    # Non-domain PCs ignore self-hosted ExtensionInstallForcelist unless the device
    # is treated as enrolled for device management (Windows 11 Pro supports this marker).
    $enrollmentId = $script:FakeMdmEnrollmentId
    $enrollPath = "HKLM:\SOFTWARE\Microsoft\Enrollments\$enrollmentId"
    $omadmPath = "HKLM:\SOFTWARE\Microsoft\Provisioning\OMADM\Accounts\$enrollmentId"

    if (-not (Test-Path -LiteralPath $enrollPath)) {
        New-Item -Path $enrollPath -Force | Out-Null
    }
    Set-ItemProperty -LiteralPath $enrollPath -Name 'EnrollmentState' -Value 1 -Type DWord -Force
    Set-ItemProperty -LiteralPath $enrollPath -Name 'EnrollmentType' -Value 0 -Type DWord -Force
    Set-ItemProperty -LiteralPath $enrollPath -Name 'IsFederated' -Value 0 -Type DWord -Force
    Set-ItemProperty -LiteralPath $enrollPath -Name 'UPN' -Value 'eac-training@local' -Type String -Force

    if (-not (Test-Path -LiteralPath $omadmPath)) {
        New-Item -Path $omadmPath -Force | Out-Null
    }
    Set-ItemProperty -LiteralPath $omadmPath -Name 'Flags' -Value 0x00d6fb7f -Type DWord -Force
    Set-ItemProperty -LiteralPath $omadmPath -Name 'AcctUId' -Value '0x000000000000000000000000000000000000000000000000000000000000000000000000' -Type String -Force
    Set-ItemProperty -LiteralPath $omadmPath -Name 'RoamingCount' -Value 0 -Type DWord -Force
    Set-ItemProperty -LiteralPath $omadmPath -Name 'SslClientCertReference' -Value 'MY;User;0000000000000000000000000000000000000000' -Type String -Force
    Set-ItemProperty -LiteralPath $omadmPath -Name 'ProtoVer' -Value '1.2' -Type String -Force
}

function Deploy-UnpackedExtension {
    $src = Join-Path $PSScriptRoot 'google-serp-cleanup'
    $dest = Join-Path $script:ExtensionDataPath 'google-serp-cleanup-unpacked'

    if (-not (Test-Path -LiteralPath $src)) {
        throw 'google-serp-cleanup source folder was not found.'
    }

    if (Test-Path -LiteralPath $dest) {
        Remove-Item -LiteralPath $dest -Recurse -Force
    }

    Copy-Item -LiteralPath $src -Destination $dest -Recurse -Force
    return $dest
}

function Register-EdgeExternalExtension {
    param(
        [string]$ExtensionId,
        [string]$UnpackedPath,
        [string]$Version
    )

    $created = @()
    foreach ($base in @(
            'HKLM:\SOFTWARE\Microsoft\Edge\Extensions',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Edge\Extensions'
        )) {
        $regPath = Join-Path $base $ExtensionId
        if (-not (Test-Path -LiteralPath $base)) {
            New-Item -Path $base -Force | Out-Null
        }
        if (-not (Test-Path -LiteralPath $regPath)) {
            New-Item -Path $regPath -Force | Out-Null
        }
        Set-ItemProperty -LiteralPath $regPath -Name 'path' -Value $UnpackedPath -Type String -Force
        Set-ItemProperty -LiteralPath $regPath -Name 'version' -Value $Version -Type String -Force
        $created += $regPath
    }

    return $created
}

function Install-TrainingBrowserShortcuts {
    param(
        [string]$EdgeExe,
        [string]$UnpackedPath
    )

    $modified = @()
    $shell = New-Object -ComObject WScript.Shell
    $programs = [Environment]::GetFolderPath('CommonPrograms')

    $legacyChromeShortcut = Join-Path $programs 'EAC Training Google Chrome.lnk'
    if (Test-Path -LiteralPath $legacyChromeShortcut) {
        Remove-Item -LiteralPath $legacyChromeShortcut -Force
    }

    if (-not $EdgeExe) {
        return $modified
    }

    $profilePath = Join-Path $script:ExtensionDataPath 'edge-training-profile'
    $loadArg = "--user-data-dir=`"$profilePath`" --load-extension=`"$UnpackedPath`""
    $shortcutPath = Join-Path $programs 'EAC Training Microsoft Edge.lnk'
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $EdgeExe
    $shortcut.Arguments = $loadArg
    $shortcut.Description = 'EAC training Microsoft Edge with Google SERP cleanup extension'
    $shortcut.Save()

    $modified += [ordered]@{
        Path              = $shortcutPath
        TargetPath        = $EdgeExe
        OriginalArguments = ''
        Created           = $true
    }

    return $modified
}

function Set-TrainingExtensions {
    param(
        [string]$BasePath,
        [string]$ExtensionId
    )

    foreach ($name in @('ExtensionInstallBlocklist', 'ExtensionInstallAllowlist', 'ExtensionInstallForcelist', 'ExtensionInstallTypeBlocklist', 'ExtensionInstallSources', 'ExtensionSettings')) {
        $path = Join-Path $BasePath $name
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Recurse -Force
        }
    }

    # Non-domain PCs cannot force_install self-hosted extensions (Microsoft Edge policy limitation).
    # Allow only the training extension ID, block extension stores, and load via registry/--load-extension.
    $settings = [ordered]@{
        $ExtensionId = @{
            installation_mode = 'allowed'
        }
        ("update_url:$($script:EdgeAddOnsUpdateUrl)") = @{
            installation_mode = 'blocked'
        }
        ("update_url:$($script:ChromeWebStoreUpdateUrl)") = @{
            installation_mode = 'blocked'
        }
    }

    $json = $settings | ConvertTo-Json -Compress -Depth 5
    Set-StringPolicy -Path $BasePath -Name 'ExtensionSettings' -Value $json

    $sourcesPath = Join-Path $BasePath 'ExtensionInstallSources'
    New-Item -Path $sourcesPath -Force | Out-Null
    New-ItemProperty -LiteralPath $sourcesPath -Name '1' -PropertyType String -Value "$($script:ExtensionHostUrl)*" -Force | Out-Null

    Set-DwordPolicy -Path $BasePath -Name 'BlockExternalExtensions' -Value 0
    Set-DwordPolicy -Path $BasePath -Name 'DeveloperToolsAvailability' -Value 0
}

function Set-UrlBlocklist {
    param(
        [string]$BasePath,
        [string[]]$Urls
    )

    $blockPath = Join-Path $BasePath 'URLBlocklist'
    if (Test-Path -LiteralPath $blockPath) {
        Remove-Item -LiteralPath $blockPath -Recurse -Force
    }
    New-Item -Path $blockPath -Force | Out-Null

    $index = 1
    foreach ($url in $Urls) {
        New-ItemProperty -LiteralPath $blockPath -Name ([string]$index) -PropertyType String -Value $url -Force | Out-Null
        $index++
    }
}

function Enable-AlternateBrowserBlock {
    param([string[]]$ExeNames)

    $created = @()
    foreach ($exe in $ExeNames) {
        $ifeoPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$exe"
        if (-not (Test-Path -LiteralPath $ifeoPath)) {
            New-Item -Path $ifeoPath -Force | Out-Null
        }
        New-ItemProperty -LiteralPath $ifeoPath -Name 'Debugger' -PropertyType String -Value 'systray.exe' -Force | Out-Null
        $created += $exe
    }
    return $created
}

try {
    if (-not (Test-IsAdministrator)) {
        throw 'Administrator privileges are required. Run apply.bat as administrator.'
    }

    $MarkerPath = Join-Path $PSScriptRoot 'applied-marker.json'

    Write-Host ''
    Write-Host '========================================' -ForegroundColor Cyan
    Write-Host ' Browser AI Restriction - Apply' -ForegroundColor Cyan
    Write-Host '========================================' -ForegroundColor Cyan
    Write-Host ''

    if (Test-Path -LiteralPath $MarkerPath) {
        Write-Host 'Warning: This may already be applied.' -ForegroundColor Yellow
        Write-Host ''
    }

    $edgePath = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
    # udm=14 = Google "Web" filter (no AI Overviews). {google:baseURL} is Chromium's regional Google URL.
    # UI "%s" in manual setup maps to "{searchTerms}" in enterprise policy.
    $googleWebSearchUrl = '{google:baseURL}search?udm=14&q={searchTerms}'
    # URLBlocklist uses Chromium filter format (not the [*.]domain site-policy format).
    $blockedSearchUrls = @(
        'bing.com',
        'copilot.microsoft.com'
    )

    Write-Host '[1/6] Enabling device-management marker (non-domain PCs)...' -ForegroundColor Green
    Enable-FakeMdmEnrollment
    Write-Host '  Fake MDM enrollment marker applied' -ForegroundColor DarkGray

    Write-Host '[2/6] Installing Google SERP cleanup extension...' -ForegroundColor Green
    $serpExtension = Install-GoogleSerpCleanupExtension
    Register-ExtensionUpdateHost
    if (Test-ExtensionUpdateHost) {
        Write-Host '  Local update host: OK' -ForegroundColor DarkGray
    }
    else {
        Write-Host '  Warning: Local update host did not respond yet. Reboot if the extension is missing.' -ForegroundColor Yellow
    }
    Write-Host "  Extension ID: $($serpExtension.Id)" -ForegroundColor DarkGray
    Write-Host "  Update URL: $($serpExtension.HttpUpdateUrl)" -ForegroundColor DarkGray
    $unpackedExtensionPath = Deploy-UnpackedExtension
    Write-Host "  Unpacked path: $unpackedExtensionPath" -ForegroundColor DarkGray
    $extensionRegistryPaths = Register-EdgeExternalExtension -ExtensionId $serpExtension.Id -UnpackedPath $unpackedExtensionPath -Version $serpExtension.Version
    Write-Host "  Registry external extension: $($extensionRegistryPaths.Count) keys" -ForegroundColor DarkGray

    $edgeExeCandidates = @(
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
        "${env:ProgramFiles}\Microsoft\Edge\Application\msedge.exe"
    )
    $edgeExe = $edgeExeCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $edgeExe) {
        throw 'Microsoft Edge was not found. Install Edge before applying.'
    }

    Write-Host '[3/6] Creating training browser shortcut...' -ForegroundColor Green
    $modifiedShortcuts = Install-TrainingBrowserShortcuts -EdgeExe $edgeExe -UnpackedPath $unpackedExtensionPath
    Write-Host "  Shortcuts created: $($modifiedShortcuts.Count)" -ForegroundColor DarkGray

    Write-Host '[4/6] Applying Microsoft Edge policies...' -ForegroundColor Green
    Set-DwordPolicy -Path $edgePath -Name 'Microsoft365CopilotChatIconEnabled' -Value 0
    Set-DwordPolicy -Path $edgePath -Name 'NewTabPageBingChatEnabled' -Value 0
    Set-DwordPolicy -Path $edgePath -Name 'CopilotAddressBarSuggestionsEnabled' -Value 0
    Set-DwordPolicy -Path $edgePath -Name 'HubsSidebarEnabled' -Value 0
    Set-DwordPolicy -Path $edgePath -Name 'CopilotPageContext' -Value 0
    Set-DwordPolicy -Path $edgePath -Name 'BuiltInAIAPIsEnabled' -Value 0
    Set-DwordPolicy -Path $edgePath -Name 'DefaultSearchProviderEnabled' -Value 1
    Set-StringPolicy -Path $edgePath -Name 'DefaultSearchProviderName' -Value 'Google'
    Set-StringPolicy -Path $edgePath -Name 'DefaultSearchProviderSearchURL' -Value $googleWebSearchUrl
    Set-DwordPolicy -Path $edgePath -Name 'SearchSuggestEnabled' -Value 0
    # Address-bar-only search: hide toolbar search box and blank new tab page
    Set-DwordPolicy -Path $edgePath -Name 'AdditionalSearchBoxEnabled' -Value 0
    Set-StringPolicy -Path $edgePath -Name 'NewTabPageSearchBox' -Value 'redirect'
    Set-StringPolicy -Path $edgePath -Name 'NewTabPageLocation' -Value 'about:blank'
    Set-DwordPolicy -Path $edgePath -Name 'CopilotNewTabPageEnabled' -Value 0
    Set-DwordPolicy -Path $edgePath -Name 'ExtensionDeveloperModeSettings' -Value 0
    Set-TrainingExtensions -BasePath $edgePath -ExtensionId $serpExtension.Id
    Set-UrlBlocklist -BasePath $edgePath -Urls $blockedSearchUrls

    Write-Host '[5/6] Blocking alternate browsers (including Google Chrome)...' -ForegroundColor Green
    $blockedBrowsers = @(
        'chrome.exe',
        'firefox.exe',
        'waterfox.exe',
        'brave.exe',
        'opera.exe',
        'vivaldi.exe',
        'chromium.exe',
        'dragon.exe',
        'slimjet.exe',
        'maxthon.exe'
    )
    $blocked = Enable-AlternateBrowserBlock -ExeNames $blockedBrowsers

    Write-Host '[6/6] Saving apply marker...' -ForegroundColor Green
    $marker = [ordered]@{
        AppliedAt               = (Get-Date).ToString('o')
        ComputerName            = $env:COMPUTERNAME
        TargetBrowser           = 'Microsoft Edge'
        EdgePolicyPath          = 'HKLM\SOFTWARE\Policies\Microsoft\Edge'
        BlockedBrowserExes      = $blocked
        BlockedSearchUrls       = $blockedSearchUrls
        SerpCleanupExtensionId  = $serpExtension.Id
        SerpCleanupUpdateUrl    = $serpExtension.HttpUpdateUrl
        UnpackedExtensionPath   = $unpackedExtensionPath
        ExtensionRegistryPaths  = @($extensionRegistryPaths)
        FakeMdmEnrollmentId     = $script:FakeMdmEnrollmentId
        ModifiedShortcuts       = @($modifiedShortcuts)
        InstallHelper           = 'install-training-extension.bat'
    }
    $marker | ConvertTo-Json -Depth 4 | Set-Content -Path $MarkerPath -Encoding UTF8

    if (Test-Path -LiteralPath $LogPath) {
        Remove-Item -LiteralPath $LogPath -Force
    }

    Write-Host ''
    Write-Host 'Apply completed.' -ForegroundColor Green
    Write-Host ''
    Write-Host 'Next steps:' -ForegroundColor Yellow
    Write-Host '  1. Fully quit Microsoft Edge (all windows), then reboot if possible'
    Write-Host '  2. Start Menu -> EAC Training Microsoft Edge (do NOT use the normal Edge icon)'
    Write-Host '  3. Confirm edge://extensions shows EAC Training Google SERP Cleanup'
    Write-Host '  4. Search from the address bar (not bing.com directly)'
    Write-Host '  5. Share network-blocklist.txt with network team (recommended)'
    Write-Host ''
    Write-Host 'Important:' -ForegroundColor Yellow
    Write-Host '  Self-hosted force_installed does not work on non-domain PCs (Edge policy).'
    Write-Host '  The extension loads via registry + --load-extension training shortcut.'
    Write-Host '  If missing, run check-extension-install.bat.'
    Write-Host ''
    Write-Host 'Note:' -ForegroundColor Yellow
    Write-Host '  Google result-page UI (AI Mode tab / search box) is hidden by the training extension.'
    Write-Host '  Google may change its page layout; update content.js if elements reappear.'
    Write-Host ''
}
catch {
    $message = $_.Exception.Message
    $stack = $_.ScriptStackTrace
    Write-Host ''
    Write-Host 'ERROR:' -ForegroundColor Red
    Write-Host $message -ForegroundColor Red
    if ($stack) {
        Write-Host $stack -ForegroundColor DarkRed
    }
    Write-Log $message
    if ($stack) {
        Write-Log $stack
    }
    exit 1
}
