[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'

$herdrHome = if ([string]::IsNullOrWhiteSpace($env:HERDR_HOME)) {
    Join-Path $env:USERPROFILE '.herdr'
} else {
    $env:HERDR_HOME
}
$standalone = Join-Path $herdrHome 'packages/standalone'
if (!$PSCmdlet.ShouldProcess($standalone, 'Build and replace herdr')) { return }

$release = & "$PSScriptRoot/build_windows.ps1"

$lock = [IO.File]::Open((Join-Path $standalone 'install.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
try {
    $current = Get-Item -LiteralPath (Join-Path $standalone 'current')
    $releaseDir = $current.ResolveLinkTarget($true) ?? $current
    $installed = Join-Path $releaseDir.FullName 'herdr.exe'
    Write-Output "Install target: $installed"
    $previousHash = (Get-FileHash -LiteralPath $installed).Hash
    if ($previousHash -eq (Get-FileHash -LiteralPath $release).Hash) {
        Write-Output 'This build is already installed.'
        return
    }

    $backup = "$installed.bak"
    $staged = Join-Path $releaseDir.FullName ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::Copy($release, $staged)
        [IO.File]::Replace($staged, $installed, $backup)
    } catch [IO.IOException] {
        # On ERROR_UNABLE_TO_MOVE_REPLACEMENT_2, ReplaceFile has already renamed the original.
        if (($_.Exception.GetBaseException().HResult -band 0xffff) -eq 1177) {
            [IO.File]::Move($backup, $installed)
        }
        throw
    } finally {
        [IO.File]::Delete($staged)
    }
    Write-Output "Installed: $installed"
    Write-Output "Previous executable: $backup"
} finally {
    $lock.Dispose()
}
