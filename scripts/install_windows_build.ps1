$ErrorActionPreference = 'Stop'

$herdrHome = if ([string]::IsNullOrWhiteSpace($env:HERDR_HOME)) {
    Join-Path $env:USERPROFILE '.herdr'
} else {
    $env:HERDR_HOME
}
$standalone = Join-Path $herdrHome 'packages/standalone'

# The Windows standalone installer ships the x64 bundle on both x64 and ARM64.
$release = cargo build --target x86_64-pc-windows-msvc --release --locked --bin herdr --message-format=json-render-diagnostics |
    ConvertFrom-Json |
    Where-Object { $_.reason -eq 'compiler-artifact' -and $_.target.name -eq 'herdr' -and $_.executable } |
    Select-Object -ExpandProperty executable
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
if (-not $release) { throw 'Cargo did not report a herdr executable.' }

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
