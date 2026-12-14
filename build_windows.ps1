param(
    [string]$Godot = "godot_console.exe",
    [string]$Runtime = "godot.exe"
)
$ErrorActionPreference = "Stop"
Push-Location $PSScriptRoot
try {
    $build = Join-Path $PSScriptRoot "build"
    $out = Join-Path $build "Aero"
    $stage = Join-Path $build "windows-stage"
    New-Item -ItemType Directory -Force -Path $out,$stage | Out-Null
    New-Item -ItemType File -Force -Path "$build\.gdignore" | Out-Null
    $engine = Get-Item -LiteralPath (Get-Command $Runtime).Source
    if ($engine.LinkType -eq 'SymbolicLink') { $engine = Get-Item -LiteralPath @($engine.Target)[0] }
    $pack = Join-Path $stage "game.pck"
    $exe = Join-Path $stage "Aero.exe"
    if (Test-Path -LiteralPath $pack) { Remove-Item -LiteralPath $pack }
    & $Godot --headless --log-file "$build\export.log" --export-pack Windows $pack
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $pack)) { throw 'Pack export failed' }
    & $Godot --headless --log-file "$build\notices.log" -s tests/notices.gd
    if ($LASTEXITCODE -ne 0) { throw 'License generation failed' }

    # Godot reads an embedded pack by its aligned data, 64-bit size and GDPC footer.
    # This works with the local x64 engine when official release templates are absent.
    Copy-Item -LiteralPath $engine.FullName -Destination $exe -Force
    $stream = [IO.File]::Open($exe, 'Append', 'Write')
    try {
        while ($stream.Position % 8) { $stream.WriteByte(0) }
        $data = [IO.File]::ReadAllBytes($pack)
        $stream.Write($data,0,$data.Length)
        $stream.Write([BitConverter]::GetBytes([int64]$data.LongLength),0,8)
        $stream.Write([Text.Encoding]::ASCII.GetBytes("GDPC"),0,4)
    } finally { $stream.Dispose() }

    # Exercise the staged executable itself without an adjacent Aero.pck.
    foreach ($case in @('wrist','smash')) {
        $log = "$build\verify-$case.log"
        if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log }
        $argsList = "--headless --log-file `"$log`" -s `"$PSScriptRoot\tests\$case.gd`" --quit-after 20"
        $proc = Start-Process -FilePath $exe -WorkingDirectory $stage -ArgumentList $argsList -WindowStyle Hidden -Wait -PassThru
        $expected = if ($case -eq 'wrist') { 'guard samples \d+ failures 0' } else { 'Smash tests failed: 0' }
        if ($proc.ExitCode -ne 0 -or (Select-String -Quiet -Path $log -Pattern 'SCRIPT ERROR') -or !(Select-String -Quiet -Path $log -Pattern $expected)) { throw "$case failed" }
    }
    Copy-Item -LiteralPath "README.md" -Destination "$out\README.txt"
    Copy-Item -LiteralPath "$out\Godot-LICENSE.txt" -Destination "$build\Godot-LICENSE.txt"
    # Keep the old subdirectory entry in sync. The root EXE is self-contained.
    Copy-Item -LiteralPath $pack -Destination "$out\Aero.pck" -Force
    Copy-Item -LiteralPath $exe -Destination "$out\Aero.exe" -Force
    Move-Item -LiteralPath $exe -Destination "$build\Aero.exe" -Force
    if ((Get-FileHash "$out\Aero.exe").Hash -ne (Get-FileHash "$build\Aero.exe").Hash) { throw 'EXE mismatch' }
    Write-Output "Updated $build\Aero.exe and $out\Aero.exe"
} finally {
    Pop-Location
}
