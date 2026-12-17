param(
    [Parameter(Mandatory = $true)]
    [string]$WebRoot,
    [int]$StartPort = 8743
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $WebRoot -PathType Container)) {
    Write-Error "Web root directory not found: $WebRoot"
    exit 1
}

$resolvedRoot = [System.IO.Path]::GetFullPath($WebRoot).TrimEnd('\', '/')
$rootPrefix = $resolvedRoot + [System.IO.Path]::DirectorySeparatorChar

$mimeTypes = @{
    '.html'  = 'text/html; charset=utf-8'
    '.js'    = 'application/javascript; charset=utf-8'
    '.mjs'   = 'application/javascript; charset=utf-8'
    '.wasm'  = 'application/wasm'
    '.json'  = 'application/json; charset=utf-8'
    '.css'   = 'text/css; charset=utf-8'
    '.png'   = 'image/png'
    '.jpg'   = 'image/jpeg'
    '.jpeg'  = 'image/jpeg'
    '.gif'   = 'image/gif'
    '.svg'   = 'image/svg+xml'
    '.ico'   = 'image/x-icon'
    '.otf'   = 'font/otf'
    '.ttf'   = 'font/ttf'
    '.woff'  = 'font/woff'
    '.woff2' = 'font/woff2'
}

$listener = $null
$boundPort = $null

for ($p = $StartPort; $p -le ($StartPort + 10); $p++) {
    $candidate = New-Object System.Net.HttpListener
    $candidate.Prefixes.Add("http://localhost:$p/")
    try {
        $candidate.Start()
        $listener = $candidate
        $boundPort = $p
        break
    } catch {
        try { $candidate.Close() } catch {}
    }
}

if ($null -eq $listener) {
    Write-Error "Failed to bind http://localhost on ports $StartPort..$($StartPort + 10)."
    exit 1
}

$url = "http://localhost:$boundPort/"

function Open-StudioBrowser {
    param([string]$TargetUrl)

    $candidates = @(
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
        "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
        "$env:LOCALAPPDATA\Microsoft\Edge\Application\msedge.exe"
    )

    foreach ($exe in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($exe) -and (Test-Path -LiteralPath $exe -PathType Leaf)) {
            Start-Process -FilePath $exe -ArgumentList $TargetUrl | Out-Null
            return
        }
    }

    Start-Process $TargetUrl | Out-Null
}

function Add-SecurityHeaders {
    param([System.Net.HttpListenerResponse]$Response)
    $Response.Headers['Cache-Control'] = 'no-store, no-cache, must-revalidate'
    $Response.Headers['Pragma'] = 'no-cache'
    $Response.Headers['Expires'] = '0'
    $Response.Headers['X-Content-Type-Options'] = 'nosniff'
    $Response.Headers['X-Frame-Options'] = 'DENY'
    $Response.Headers['Referrer-Policy'] = 'no-referrer'
}

Write-Host ""
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "  Redragon K743 Studio (WebHID Local Server)" -ForegroundColor White
Write-Host "  URL: $url (loopback only)" -ForegroundColor Green
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Tips for Windows testing:" -ForegroundColor Yellow
Write-Host "  1. Close the official Redragon software if it is running (avoids HID contention)."
Write-Host "  2. Connect your K743SP-PRO-RGB via USB-C wired mode (or 2.4GHz dongle)."
Write-Host "  3. Use Google Chrome or Microsoft Edge (WebHID required)."
Write-Host "  4. Press Ctrl+C in this window to stop the server."
Write-Host ""

Open-StudioBrowser -TargetUrl $url

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $request = $context.Request
        $response = $context.Response

        try {
            Add-SecurityHeaders -Response $response

            $method = $request.HttpMethod.ToUpperInvariant()
            if ($method -ne 'GET' -and $method -ne 'HEAD') {
                $response.Headers['Allow'] = 'GET, HEAD'
                $response.StatusCode = 405
                $response.Close()
                continue
            }

            $relPath = [System.Uri]::UnescapeDataString($request.Url.AbsolutePath)
            if ($relPath.Contains(':') -or $relPath.Contains([char]0)) {
                $response.StatusCode = 403
                $response.Close()
                continue
            }

            $relPath = $relPath.TrimStart('/', '\')
            if ([string]::IsNullOrWhiteSpace($relPath)) {
                $relPath = 'index.html'
            }

            $relNative = $relPath -replace '/', [System.IO.Path]::DirectorySeparatorChar
            $fullPath = [System.IO.Path]::GetFullPath((Join-Path $resolvedRoot $relNative))

            if (-not $fullPath.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                $response.StatusCode = 403
                $response.Close()
                continue
            }

            if (Test-Path -LiteralPath $fullPath -PathType Container) {
                $fullPath = [System.IO.Path]::GetFullPath((Join-Path $fullPath 'index.html'))
                if (-not $fullPath.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $response.StatusCode = 403
                    $response.Close()
                    continue
                }
            }

            if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
                $response.StatusCode = 404
                if ($method -eq 'GET') {
                    $errBytes = [System.Text.Encoding]::UTF8.GetBytes("Not Found")
                    $response.OutputStream.Write($errBytes, 0, $errBytes.Length)
                }
                $response.Close()
                continue
            }

            $item = Get-Item -LiteralPath $fullPath -Force
            if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                $response.StatusCode = 403
                $response.Close()
                continue
            }

            $ext = [System.IO.Path]::GetExtension($fullPath).ToLowerInvariant()
            $contentType = $mimeTypes[$ext]
            if ([string]::IsNullOrWhiteSpace($contentType)) {
                $contentType = 'application/octet-stream'
            }

            $bytes = [System.IO.File]::ReadAllBytes($fullPath)
            $response.ContentType = $contentType
            $response.ContentLength64 = $bytes.Length
            $response.StatusCode = 200
            if ($method -eq 'GET') {
                $response.OutputStream.Write($bytes, 0, $bytes.Length)
            }
            $response.OutputStream.Close()
        } catch {
            try {
                $response.StatusCode = 500
                $response.Close()
            } catch {}
        }
    }
} finally {
    try { $listener.Stop() } catch {}
    try { $listener.Close() } catch {}
}
