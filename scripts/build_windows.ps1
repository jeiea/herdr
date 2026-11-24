$ErrorActionPreference = 'Stop'

# The Windows standalone installer ships the x64 bundle on both x64 and ARM64.
$release = cargo build --target x86_64-pc-windows-msvc --release --locked --bin herdr --message-format=json-render-diagnostics |
    ConvertFrom-Json |
    Where-Object { $_.reason -eq 'compiler-artifact' -and $_.target.name -eq 'herdr' -and $_.executable } |
    Select-Object -ExpandProperty executable -Last 1
if ($LASTEXITCODE -ne 0) { throw "Cargo build failed ($LASTEXITCODE)." }
if (!$release) { throw 'Cargo did not report a herdr executable.' }
$release
