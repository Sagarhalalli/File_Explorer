param(
    [string]$Root = $env:USERPROFILE,
    [int]$Port = 8765,
    [switch]$AllowAllDrives
)

$scriptPath = Join-Path $PSScriptRoot "backend\server.py"
$argsList = @($scriptPath, "--port", $Port, "--root", $Root)
if ($AllowAllDrives) {
    $argsList += "--allow-all-drives"
}

Write-Host "Starting File Explorer backend..." -ForegroundColor Cyan
python @argsList
