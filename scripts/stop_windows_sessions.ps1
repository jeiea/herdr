[CmdletBinding(SupportsShouldProcess)]
param([string]$OpenTerminal, [switch]$Detached)
$ErrorActionPreference = 'Stop'

function Get-RunningHerdrSession {
    $json = herdr.exe session list --json
    if ($LASTEXITCODE -ne 0) { throw "Cannot list herdr sessions ($LASTEXITCODE)." }
    $sessions = ($json | ConvertFrom-Json).sessions
    if (!$sessions) { throw 'Cannot verify the local herdr session list.' }
    foreach ($session in $sessions) {
        if (!$session.name -or $session.running -isnot [bool]) { throw 'Invalid herdr session data.' }
        if ($session.PSObject.Properties['connection_error']) { throw "$($session.name) connection failed: $($session.connection_error)" }
        if ($session.running) { $session.name }
    }
}

if (!$PSCmdlet.ShouldProcess('All local herdr sessions', 'Stop sessions and their pane processes')) { return }
if ($env:HERDR_ENV -eq '1') {
    $environment = @{
        HERDR_ENV = $null; HERDR_SESSION = $null; HERDR_BIN_PATH = $null
        HERDR_SOCKET_PATH = $null; HERDR_CLIENT_SOCKET_PATH = $null
        HERDR_WORKSPACE_ID = $null; HERDR_TAB_ID = $null; HERDR_PANE_ID = $null
    }
    $arguments = @('-NoLogo', '-NoProfile', '-NonInteractive', '-File', ('"{0}"' -f $PSCommandPath), '-Detached')
    if ($OpenTerminal) { $arguments += '-OpenTerminal', ('"{0}"' -f $OpenTerminal) }
    Start-Process -FilePath "$PSHOME/pwsh.exe" -WindowStyle Hidden -Environment $environment -ArgumentList $arguments
    return
}

try {
    $running = @(Get-RunningHerdrSession)
    foreach ($name in $running) {
        herdr.exe session stop '--' $name
        if ($LASTEXITCODE -ne 0) { throw "Cannot stop herdr session $name ($LASTEXITCODE)." }
    }
    $remaining = @(Get-RunningHerdrSession)
    if ($remaining) { throw "Still running: $($remaining -join ', ')" }
    if ($OpenTerminal) { Start-Process -FilePath $OpenTerminal -WindowStyle Normal }
} catch {
    if ($Detached) { (New-Object -ComObject WScript.Shell).Popup($_.Exception.Message, 0, 'Herdr', 16) }
    throw
}
