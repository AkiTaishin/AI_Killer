$ErrorActionPreference = 'Stop'
$root = 'C:\ProgramData\EAC-BrowserRestriction'
$prefix = 'http://127.0.0.1:17890/'
$logPath = Join-Path $root 'host.log'
$mutexName = 'Global\EAC-BrowserRestriction-ExtensionHost'

function Write-HostLog {
    param([string]$Message)
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try {
        Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
    }
    catch {
        # ignore log write failures
    }
}

$mutex = New-Object System.Threading.Mutex($false, $mutexName)
if (-not $mutex.WaitOne(0, $false)) {
    exit 0
}

try {
    if (-not (Test-Path -LiteralPath $root)) {
        Write-HostLog 'ERROR: ProgramData folder not found.'
        exit 1
    }

    $listener = New-Object System.Net.HttpListener
    $listener.Prefixes.Add($prefix)
    $listener.Start()
    Write-HostLog "STARTED: listening on $prefix"

    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $requestPath = $context.Request.Url.LocalPath.TrimStart('/')

        switch ($requestPath) {
            'updates.xml' { $filePath = Join-Path $root 'updates.xml' }
            'google-serp-cleanup.crx' { $filePath = Join-Path $root 'google-serp-cleanup.crx' }
            default { $filePath = $null }
        }

        if (-not $filePath -or -not (Test-Path -LiteralPath $filePath)) {
            Write-HostLog "WARN: 404 $requestPath"
            $context.Response.StatusCode = 404
            $context.Response.Close()
            continue
        }

        $bytes = [System.IO.File]::ReadAllBytes($filePath)
        if ($filePath.EndsWith('.crx')) {
            $context.Response.ContentType = 'application/x-chrome-extension'
        }
        else {
            $context.Response.ContentType = 'application/xml'
        }

        $context.Response.ContentLength64 = $bytes.Length
        $context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
        $context.Response.Close()
    }
}
catch {
    Write-HostLog "ERROR: $($_.Exception.Message)"
    exit 1
}
finally {
    if ($mutex) {
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }
}
