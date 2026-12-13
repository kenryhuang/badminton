param(
    [string]$Godot = "godot_console.exe",
    [string]$Runtime = "godot.exe"
)
$ErrorActionPreference = "Stop"
Push-Location $PSScriptRoot
try {
    $out = Join-Path $PSScriptRoot "build\Aero"
    New-Item -ItemType Directory -Force -Path $out | Out-Null
    New-Item -ItemType File -Force -Path "build\.gdignore" | Out-Null
    $engine = Get-Item -LiteralPath (Get-Command $Runtime).Source
    if ($engine.LinkType -eq 'SymbolicLink') { $engine = Get-Item -LiteralPath @($engine.Target)[0] }
    $exe = Join-Path $out "Aero.exe"
    $stage = Join-Path $PSScriptRoot "build\Aero-next.pck"
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage }
    & $Godot --headless --log-file "$PSScriptRoot\build\export.log" --export-pack Windows $stage
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $stage)) { throw 'Pack export failed' }
    & $Godot --headless --log-file "$PSScriptRoot\build\verify.log" --main-pack $stage -s "$PSScriptRoot\tests\wrist.gd" --quit-after 20
    if ($LASTEXITCODE -ne 0 -or !(Select-String -Quiet -Path "build\verify.log" -Pattern 'guard samples \d+ failures 0')) { throw 'Pose checks failed' }
    if (!(Test-Path -LiteralPath $exe) -or (Get-FileHash $exe).Hash -ne (Get-FileHash $engine.FullName).Hash) {
        Copy-Item -LiteralPath $engine.FullName -Destination $exe
    }
    & $Godot --headless --log-file "$PSScriptRoot\build\notices.log" -s tests/notices.gd
    if ($LASTEXITCODE -ne 0) { throw 'License generation failed' }
    Copy-Item -LiteralPath "README.md" -Destination "$out\README.txt"
    Move-Item -Force -LiteralPath $stage -Destination "$out\Aero.pck"
    Write-Output "Updated $exe and its data pack."
} finally {
    Pop-Location
}
