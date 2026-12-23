$ErrorActionPreference = 'Stop'
$exe = if ($env:TICK_TAPE_EXE) { $env:TICK_TAPE_EXE } else { Join-Path $env:LOCALAPPDATA 'Programs\TickTape\TickTape.exe' }
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { Write-Output 'OFFLINE'; exit 2 }
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$input | & $exe --add-json | Write-Output
exit $LASTEXITCODE
