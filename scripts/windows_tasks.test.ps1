$ErrorActionPreference = 'Stop'
function Assert($Condition, $Message) {
    if (!$Condition) { throw $Message }
}

$root = [IO.Directory]::CreateTempSubdirectory().FullName
$current = New-Item -ItemType Directory -Path "$root/packages/standalone/current"
$installed = Join-Path $current.FullName 'herdr.exe'
$release = Join-Path $root 'release.exe'
$previousHome = $env:HERDR_HOME
$previousTerminal = $env:HERDR_RESTART_TERMINAL
$previousSession = $env:HERDR_ENV
$calls = [Collections.Generic.List[string]]::new()

function cargo {
    $calls.Add('build')
    $global:LASTEXITCODE = [int]($failure -eq 'build')
    @{reason='compiler-artifact'; target=@{name='herdr'}; executable=$release} | ConvertTo-Json -Compress
}

function herdr.exe {
    $calls.Add("$args")
    $global:LASTEXITCODE = [int]($failure -eq $args[1])
    if ($args[1] -ne 'list') { return }
    if ($failure -eq 'access') { return '{"sessions":[{"name":"default","running":true},{"name":"admin","running":false,"connection_error":"denied"}]}' }
    if ($failure -eq 'invalid') { return '{"sessions":[{"name":"default","running":"false"}]}' }
    if ($calls.Contains('session stop -- default') -and $failure -ne 'running') {
        return '{"sessions":[{"name":"default","running":false}]}'
    }
    return '{"sessions":[{"name":"default","running":true},{"name":"old","running":false},{"name":"-work","running":true}]}'
}

function Start-Process($FilePath, $ArgumentList, $Environment, $WindowStyle) {
    if ($env:HERDR_ENV) {
        Assert ($Environment.ContainsKey('HERDR_ENV') -and !$Environment.HERDR_ENV -and
            $Environment.ContainsKey('HERDR_SOCKET_PATH') -and !$Environment.HERDR_SOCKET_PATH) 'Do not inherit the old session'
        Assert ($WindowStyle -eq 'Hidden' -and "$ArgumentList" -match '-NoProfile.*stop_windows_sessions.ps1.*-OpenTerminal') 'Independent shell must finish the restart'
        $calls.Add('detach')
    } else {
        Assert ($FilePath -eq $env:HERDR_RESTART_TERMINAL) 'Open the configured terminal'
        $calls.Add('open')
    }
}

try {
    $env:HERDR_HOME = $root
    $env:HERDR_RESTART_TERMINAL = Join-Path $PSHOME 'pwsh.exe'
    $env:HERDR_ENV = $null
    [IO.File]::WriteAllText($installed, 'old')
    [IO.File]::WriteAllText($release, 'new')
    & "$PSScriptRoot/build_windows.ps1"
    Assert ([IO.File]::ReadAllText($installed) -eq 'old') 'Build must not install'
    $calls.Clear()
    & "$PSScriptRoot/install_windows_build.ps1" -WhatIf
    & "$PSScriptRoot/update_windows.ps1" -WhatIf
    & "$PSScriptRoot/stop_windows_sessions.ps1" -WhatIf
    Assert (!$calls.Count) 'Preview must have no effects'
    & "$PSScriptRoot/update_windows.ps1"
    Assert ([IO.File]::ReadAllText($installed) -eq 'new' -and [IO.File]::ReadAllText("$installed.bak") -eq 'old') 'Keep the previous executable'
    $stop = 'session list --json|session stop -- default|session stop -- -work|session list --json'
    Assert (($calls -join '|') -eq "build|$stop|open") 'Stop running sessions before reopening once'
    $calls.Clear()
    & "$PSScriptRoot/stop_windows_sessions.ps1"
    Assert (($calls -join '|') -eq $stop) 'Stop alone must not build or open a terminal'

    foreach ($failure in 'build', 'install', 'list', 'access', 'invalid', 'stop', 'running') {
        $calls.Clear()
        $lock = if ($failure -eq 'install') { [IO.File]::Open("$root/packages/standalone/install.lock", 'Open', 'ReadWrite', 'None') }
        $caught = $false
        try { & "$PSScriptRoot/update_windows.ps1" } catch { $caught = $true }
        finally { if ($lock) { $lock.Dispose() } }
        Assert ($caught -and !$calls.Contains('open')) "Abort restart after $failure failure"
        if ($failure -in 'build','install','list','access','invalid') {
            Assert (!($calls -match 'session stop')) "Keep sessions after $failure failure"
        }
    }
    $failure = ''
    $calls.Clear()
    $env:HERDR_ENV = '1'
    & "$PSScriptRoot/update_windows.ps1"
    Assert (($calls -join '|') -eq 'build|detach') 'Detach after installing inside herdr'
    Write-Output 'PASS: Windows build, update and session shutdown'
} finally {
    $env:HERDR_HOME = $previousHome
    $env:HERDR_RESTART_TERMINAL = $previousTerminal
    $env:HERDR_ENV = $previousSession
    Assert ($root.StartsWith([IO.Path]::GetTempPath(), [StringComparison]::OrdinalIgnoreCase)) 'Check the temporary directory'
    Remove-Item -LiteralPath $root -Recurse -Force
}
