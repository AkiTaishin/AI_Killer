# Browser AI restriction restore script (UTF-8 BOM)
param()

$ErrorActionPreference = 'Stop'
$LogPath = Join-Path $PSScriptRoot 'restore-error.log'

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

function Remove-PolicyValue {
    param(
        [string]$Path,
        [string]$Name
    )
    if (Test-Path -LiteralPath $Path) {
        Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
    }
}

function Remove-ExtensionPolicies {
    param([string]$BasePath)

    foreach ($name in @('ExtensionInstallBlocklist', 'ExtensionInstallAllowlist', 'ExtensionInstallForcelist', 'ExtensionInstallSources', 'ExtensionSettings', 'ExtensionInstallTypeBlocklist')) {
        $path = Join-Path $BasePath $name
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Recurse -Force
        }
    }
}

function Unregister-ExtensionUpdateHost {
    $taskName = 'EAC-BrowserRestriction-ExtensionHost'
    $existing = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($existing) {
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    }
}

function Remove-UrlBlocklist {
    param([string]$BasePath)

    $blockPath = Join-Path $BasePath 'URLBlocklist'
    if (Test-Path -LiteralPath $blockPath) {
        Remove-Item -LiteralPath $blockPath -Recurse -Force
    }
}

function Disable-AlternateBrowserBlock {
    param([string[]]$ExeNames)

    foreach ($exe in $ExeNames) {
        $ifeoPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$exe"
        if (Test-Path -LiteralPath $ifeoPath) {
            Remove-ItemProperty -LiteralPath $ifeoPath -Name 'Debugger' -ErrorAction SilentlyContinue
            $remaining = Get-ChildItem -LiteralPath $ifeoPath -ErrorAction SilentlyContinue
            if (-not $remaining) {
                Remove-Item -LiteralPath $ifeoPath -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

function Remove-EdgeExternalExtension {
    param([string]$ExtensionId = 'epjcaocbepklifgeifbbcfnagiilgche')

    foreach ($base in @(
            'HKLM:\SOFTWARE\Microsoft\Edge\Extensions',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Edge\Extensions'
        )) {
        $regPath = Join-Path $base $ExtensionId
        if (Test-Path -LiteralPath $regPath) {
            Remove-Item -LiteralPath $regPath -Recurse -Force -ErrorAction SilentlyContinue
        }
        Remove-KeyIfEmpty -Path $base
    }
}

function Disable-FakeMdmEnrollment {
    param([string]$EnrollmentId = 'FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF')

    $enrollPath = "HKLM:\SOFTWARE\Microsoft\Enrollments\$EnrollmentId"
    $omadmPath = "HKLM:\SOFTWARE\Microsoft\Provisioning\OMADM\Accounts\$EnrollmentId"

    if (Test-Path -LiteralPath $enrollPath) {
        Remove-Item -LiteralPath $enrollPath -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $omadmPath) {
        Remove-Item -LiteralPath $omadmPath -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Restore-BrowserShortcuts {
    param($ModifiedShortcuts)

    if (-not $ModifiedShortcuts) {
        return
    }

    $shell = New-Object -ComObject WScript.Shell
    foreach ($entry in $ModifiedShortcuts) {
        $path = [string]$entry.Path
        if (-not (Test-Path -LiteralPath $path)) {
            continue
        }

        if ($entry.Created) {
            Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
            continue
        }

        $shortcut = $shell.CreateShortcut($path)
        $shortcut.Arguments = [string]$entry.OriginalArguments
        $shortcut.Save()
    }
}

function Remove-KeyIfEmpty {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }

    $items = Get-ChildItem -LiteralPath $Path -ErrorAction SilentlyContinue
    $props = Get-ItemProperty -LiteralPath $Path -ErrorAction SilentlyContinue
    $propNames = $props.PSObject.Properties.Name | Where-Object {
        $_ -notin @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')
    }

    if ((-not $items) -and (-not $propNames)) {
        Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    }
}

try {
    if (-not (Test-IsAdministrator)) {
        throw 'Administrator privileges are required. Run restore.bat as administrator.'
    }

    $MarkerPath = Join-Path $PSScriptRoot 'applied-marker.json'

    Write-Host ''
    Write-Host '========================================' -ForegroundColor Cyan
    Write-Host ' Browser AI Restriction - Restore' -ForegroundColor Cyan
    Write-Host '========================================' -ForegroundColor Cyan
    Write-Host ''

    $edgePolicyNames = @(
        'Microsoft365CopilotChatIconEnabled',
        'NewTabPageBingChatEnabled',
        'CopilotAddressBarSuggestionsEnabled',
        'HubsSidebarEnabled',
        'CopilotPageContext',
        'BuiltInAIAPIsEnabled',
        'DefaultSearchProviderEnabled',
        'DefaultSearchProviderName',
        'DefaultSearchProviderSearchURL',
        'SearchSuggestEnabled',
        'AdditionalSearchBoxEnabled',
        'NewTabPageSearchBox',
        'NewTabPageLocation',
        'CopilotNewTabPageEnabled',
        'ExtensionDeveloperModeSettings',
        'BlockExternalExtensions',
        'DeveloperToolsAvailability'
    )

    $chromePolicyNames = @(
        'GenAiDefaultSettings',
        'GeminiSettings',
        'AIModeSettings',
        'HelpMeWriteSettings',
        'GeminiActOnWebSettings',
        'GenAILocalFoundationalModelSettings',
        'HistorySearchSettings',
        'TabOrganizerSettings',
        'DevToolsGenAiSettings',
        'DefaultSearchProviderEnabled',
        'DefaultSearchProviderName',
        'DefaultSearchProviderSearchURL',
        'SearchSuggestEnabled',
        'NewTabPageLocation',
        'ExtensionDeveloperModeSettings',
        'BlockExternalExtensions',
        'DeveloperToolsAvailability'
    )

    $blockedBrowsers = @(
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

    $marker = $null
    if (Test-Path -LiteralPath $MarkerPath) {
        try {
            $marker = Get-Content -LiteralPath $MarkerPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($marker.BlockedBrowserExes) {
                $blockedBrowsers = @($marker.BlockedBrowserExes)
            }
        }
        catch {
            Write-Host 'Warning: Could not read applied-marker.json. Using default restore list.' -ForegroundColor Yellow
        }
    }

    $edgePath = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
    $chromePath = 'HKLM:\SOFTWARE\Policies\Google\Chrome'

    Write-Host '[1/7] Restoring browser shortcuts...' -ForegroundColor Green
    if ($marker -and $marker.ModifiedShortcuts) {
        Restore-BrowserShortcuts -ModifiedShortcuts $marker.ModifiedShortcuts
    }
    $legacyChromeShortcut = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'EAC Training Google Chrome.lnk'
    if (Test-Path -LiteralPath $legacyChromeShortcut) {
        Remove-Item -LiteralPath $legacyChromeShortcut -Force -ErrorAction SilentlyContinue
    }

    Write-Host '[2/7] Removing device-management marker...' -ForegroundColor Green
    $enrollmentId = 'FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF'
    if ($marker -and $marker.FakeMdmEnrollmentId) {
        $enrollmentId = [string]$marker.FakeMdmEnrollmentId
    }
    Disable-FakeMdmEnrollment -EnrollmentId $enrollmentId

    Write-Host '[3/7] Removing Microsoft Edge policies...' -ForegroundColor Green
    foreach ($name in $edgePolicyNames) {
        Remove-PolicyValue -Path $edgePath -Name $name
    }
    Remove-ExtensionPolicies -BasePath $edgePath
    Remove-UrlBlocklist -BasePath $edgePath
    Remove-KeyIfEmpty -Path $edgePath

    Write-Host '[4/7] Removing legacy Google Chrome policies (if any)...' -ForegroundColor Green
    foreach ($name in $chromePolicyNames) {
        Remove-PolicyValue -Path $chromePath -Name $name
    }
    Remove-ExtensionPolicies -BasePath $chromePath
    Remove-UrlBlocklist -BasePath $chromePath
    Remove-KeyIfEmpty -Path $chromePath

    Write-Host '[5/7] Unblocking alternate browsers...' -ForegroundColor Green
    Disable-AlternateBrowserBlock -ExeNames $blockedBrowsers

    Write-Host '[6/7] Removing Edge external extension registry...' -ForegroundColor Green
    $extensionId = 'epjcaocbepklifgeifbbcfnagiilgche'
    if ($marker -and $marker.SerpCleanupExtensionId) {
        $extensionId = [string]$marker.SerpCleanupExtensionId
    }
    Remove-EdgeExternalExtension -ExtensionId $extensionId

    Write-Host '[7/7] Removing extension update host...' -ForegroundColor Green
    Unregister-ExtensionUpdateHost
    $runKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
    Remove-ItemProperty -Path $runKey -Name 'EAC-BrowserRestriction-ExtensionHost' -ErrorAction SilentlyContinue

    if (Test-Path -LiteralPath $MarkerPath) {
        Remove-Item -LiteralPath $MarkerPath -Force
    }

    $extensionRoot = 'C:\ProgramData\EAC-BrowserRestriction'
    if (Test-Path -LiteralPath $extensionRoot) {
        Remove-Item -LiteralPath $extensionRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    if (Test-Path -LiteralPath $LogPath) {
        Remove-Item -LiteralPath $LogPath -Force
    }

    Write-Host ''
    Write-Host 'Restore completed.' -ForegroundColor Green
    Write-Host ''
    Write-Host 'Next steps:' -ForegroundColor Yellow
    Write-Host '  1. Restart Microsoft Edge'
    Write-Host '  2. Check edge://policy'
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
