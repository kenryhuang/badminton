param(
    [string]$Godot = "godot_console.exe",
    [string]$Runtime = "godot.exe"
)
$ErrorActionPreference = "Stop"

# Publish by renaming in the destination directory. A running game may keep
# its old image mapped until exit. Never terminate a player's session.
function Publish-AeroFile([string]$Source, [string]$Target) {
    $pending = "$Target.next"
    Copy-Item -LiteralPath $Source -Destination $pending -Force
    if (!(Test-Path -LiteralPath $Target)) {
        Move-Item -LiteralPath $pending -Destination $Target
        return
    }
    $previous = "$Target.previous"
    try {
        Move-Item -LiteralPath $Target -Destination $previous -Force -ErrorAction Stop
    } catch {
        # An earlier build can still be mapped by Windows under the backup name.
        if (!(Test-Path -LiteralPath $previous) -or !(Test-Path -LiteralPath $Target)) { throw }
        $previous = "$Target.previous.$([Guid]::NewGuid().ToString('N'))"
        Move-Item -LiteralPath $Target -Destination $previous -ErrorAction Stop
    }
    try {
        Move-Item -LiteralPath $pending -Destination $Target
    } catch {
        Move-Item -LiteralPath $previous -Destination $Target
        throw
    }
}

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
    foreach ($case in @('wrist','swing','turnover','pivot','step','defense','multiball','footwork','start','rhythm','reaction','recovery','linkage','approach','elastic','split','stamina','player_profiles','contact_timing','tour','tutorial','settings','stance','motion','smash','power','controls','controller','flight_test','pace','jump','aim','replay','reach','court_test','audio_timing')) {
        $log = "$build\verify-$case.log"
        if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log }
        $argsList = "--headless --log-file `"$log`" -s `"$PSScriptRoot\tests\$case.gd`" --quit-after 20"
        $proc = Start-Process -FilePath $exe -WorkingDirectory $stage -ArgumentList $argsList -WindowStyle Hidden -Wait -PassThru
        $expected = if ($case -eq 'wrist') { 'guard samples \d+ failures 0' } elseif ($case -eq 'motion') { 'Rig contacts checked: 56  failed: 0' } elseif ($case -eq 'controls') { 'Input tests failed: 0' } elseif ($case -eq 'contact_timing') { 'Contact timing tests failed: 0' } elseif ($case -eq 'flight_test') { 'Flight tests failed: 0' } elseif ($case -eq 'smash') { 'Smash tests failed: 0' } elseif ($case -eq 'court_test') { 'Court tests failed: 0' } elseif ($case -eq 'audio_timing') { 'Audio timing tests failed: 0' } else { "$case tests failed: 0" }
        if ($proc.ExitCode -ne 0 -or (Select-String -Quiet -Path $log -Pattern 'SCRIPT ERROR') -or !(Select-String -Quiet -Path $log -Pattern $expected)) { throw "$case failed" }
    }
    # Publish the exact tested engine and pack to both everyday launch paths.
    $entries = @($out, (Join-Path $build "Aero-Stance"))
    $expectedExe = (Get-FileHash -LiteralPath $exe).Hash
    $expectedPack = (Get-FileHash -LiteralPath $pack).Hash
    Copy-Item -LiteralPath "$out\Godot-LICENSE.txt" -Destination "$build\Godot-LICENSE.txt" -Force
    foreach ($entry in $entries) {
        New-Item -ItemType Directory -Force -Path $entry | Out-Null
        Copy-Item -LiteralPath "README.md" -Destination "$entry\README.txt" -Force
        Copy-Item -LiteralPath "$build\Godot-LICENSE.txt" -Destination "$entry\Godot-LICENSE.txt" -Force
        Publish-AeroFile $exe "$entry\Aero.exe"
        Publish-AeroFile $pack "$entry\Aero.pck"
        if ((Get-FileHash -LiteralPath "$entry\Aero.exe").Hash -ne $expectedExe -or
            (Get-FileHash -LiteralPath "$entry\Aero.pck").Hash -ne $expectedPack) {
            throw "Build mismatch in $entry"
        }
        Write-Output "Updated $entry\Aero.exe"
    }
    Publish-AeroFile $exe "$build\Aero.exe"
    Remove-Item -LiteralPath $exe
    if ((Get-FileHash -LiteralPath "$build\Aero.exe").Hash -ne $expectedExe) { throw 'EXE mismatch' }
    Write-Output "Updated $build\Aero.exe"
} finally {
    Pop-Location
}
