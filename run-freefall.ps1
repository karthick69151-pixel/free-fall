param(
    [string]$Text = "show me a dry run",
    [string]$Mode = "dry-run",
    [string]$Provider = "fake:demo",
    [string]$Decider = "local",
    [string]$Client = "",
    [switch]$Yes
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Brain = Join-Path $Root ".venv\Scripts\python.exe"
$Url = "ws://127.0.0.1:8765/v1/session"

if (-not $Client) {
    $targetDir = if ($env:CARGO_TARGET_DIR) { $env:CARGO_TARGET_DIR } else { "D:\ft" }
    $candidates = @(
        "D:\Freefall\bin\freefall-windows.exe",
        (Join-Path $targetDir "release\freefall-windows.exe")
    )
    $Client = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}

if (-not (Test-Path $Brain)) { throw "Python brain not installed: $Brain" }
if (-not (Test-Path $Client)) { throw "Windows client not built: $Client" }

$log = "D:\ft\run-helper.log"
"start brain=$Brain root=$Root client=$Client" | Set-Content $Log
$brainProc = Start-Process -FilePath $Brain -ArgumentList @(
    "-m", "freefall", "serve", "--host", "127.0.0.1", "--port", "8765",
    "--provider", $Provider, "--decider", $Decider
) -WorkingDirectory $Root -PassThru -RedirectStandardOutput "D:\ft\helper-brain.out" -RedirectStandardError "D:\ft\helper-brain.err"
"brain pid=$($brainProc.Id)" | Add-Content $Log

try {
    $ready = $false
    for ($i = 0; $i -lt 80; $i++) {
        try {
            $tcp = New-Object System.Net.Sockets.TcpClient
            $tcp.Connect('127.0.0.1', 8765)
            $tcp.Close()
            $ready = $true
            break
        } catch {
            "try $i exited=$($brainProc.HasExited)" | Add-Content $Log
            Start-Sleep -Milliseconds 500
        }
    }
    if (-not $ready) { throw "Brain did not start on port 8765. Run the brain manually to see errors: $Brain -m freefall serve --host 127.0.0.1 --port 8765 --provider $Provider --decider $Decider" }

    $clientArgs = @('--brain', $Url, '--mode', $Mode, '--text', $Text)
    if ($Yes) { $clientArgs += '--yes' }
    & $Client @clientArgs
    exit $LASTEXITCODE
}
finally {
    if (-not $brainProc.HasExited) {
        Stop-Process -Id $brainProc.Id -Force
    }
}
