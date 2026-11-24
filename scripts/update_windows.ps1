[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'

if (!$env:HERDR_RESTART_TERMINAL) { throw 'Set HERDR_RESTART_TERMINAL in mise.local.toml.' }
$terminal = (Get-Command $env:HERDR_RESTART_TERMINAL -CommandType Application -TotalCount 1).Source
if ($PSCmdlet.ShouldProcess('All local herdr sessions', "Install herdr, stop sessions and open $terminal")) {
    & "$PSScriptRoot/install_windows_build.ps1" -Confirm:$false
    & "$PSScriptRoot/stop_windows_sessions.ps1" -OpenTerminal $terminal -Confirm:$false
}
