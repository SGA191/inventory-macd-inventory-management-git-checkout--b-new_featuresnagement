# Static server standing in for `vite` on machines without Node.js.
# Serves client/src (unchanged), the pinned local vendor libs, and a shell page on http://localhost:3000 (localhost only).
# The .vue files are compiled in the browser by vue3-sfc-loader (see boot.js).
param([int]$Port = 3000)
$ErrorActionPreference = 'Stop'
$RunnerDir = $PSScriptRoot
$ClientDir = Join-Path (Split-Path $RunnerDir -Parent) 'client'
$Roots = @{
    '/src/'    = [IO.Path]::GetFullPath((Join-Path $ClientDir 'src'))
    '/vendor/' = [IO.Path]::GetFullPath((Join-Path $RunnerDir 'vendor'))
}
$Mime = @{
    '.js' = 'text/javascript; charset=utf-8'; '.vue' = 'text/plain; charset=utf-8'; '.css' = 'text/css; charset=utf-8'
    '.json' = 'application/json; charset=utf-8'; '.html' = 'text/html; charset=utf-8'; '.svg' = 'image/svg+xml'
    '.png' = 'image/png'; '.ico' = 'image/x-icon'
}

function Send-File($ctx, [string]$file) {
    $ext = [IO.Path]::GetExtension($file).ToLower()
    $type = $Mime[$ext]; if (-not $type) { $type = 'application/octet-stream' }
    $bytes = [IO.File]::ReadAllBytes($file)
    $res = $ctx.Response
    $res.StatusCode = 200
    $res.ContentType = $type
    $res.Headers['Cache-Control'] = 'no-store'
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.OutputStream.Close()
}
function Send-Status($ctx, [int]$code) {
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentLength64 = 0
    $ctx.Response.OutputStream.Close()
}
function Resolve-Under([string]$root, [string]$rel) {
    $full = [IO.Path]::GetFullPath((Join-Path $root $rel))
    if (-not $full.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { return $null }
    if (Test-Path -LiteralPath $full -PathType Leaf) { return $full }
    # Vite resolves extensionless imports such as './api' to .js; do the same.
    if (-not [IO.Path]::GetExtension($full) -and (Test-Path -LiteralPath "$full.js" -PathType Leaf)) { return "$full.js" }
    return $null
}

function Invoke-Route($ctx) {
    $path = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath)
    foreach ($prefix in $Roots.Keys) {
        if ($path.StartsWith($prefix)) {
            $file = Resolve-Under $Roots[$prefix] $path.Substring($prefix.Length).Replace('/', '\')
            if ($file) { Send-File $ctx $file; Write-Host "200 $path"; return }
            Send-Status $ctx 404; Write-Host "404 $path"; return
        }
    }
    if ($path -eq '/__boot.js') { Send-File $ctx (Join-Path $RunnerDir 'boot.js'); return }
    if ($path -eq '/favicon.ico') { Send-Status $ctx 204; return }
    # Everything else is an SPA route (/, /inventory, /orders, ...)
    Send-File $ctx (Join-Path $RunnerDir 'index.html'); Write-Host "200 $path (app shell)"
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Frontend (static stand-in for Vite) listening on http://localhost:$Port"
try {
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        try { Invoke-Route $ctx }
        catch { Write-Host "ERROR: $($_.Exception.Message)"; try { Send-Status $ctx 500 } catch {} }
    }
} finally { $listener.Stop() }
