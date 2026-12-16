$ErrorActionPreference = 'Stop'

function Invoke-Checked([string]$Tool, [string[]]$Arguments) {
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Tool exited with code $LASTEXITCODE."
    }
}

Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $rojo = (Get-Command rojo -CommandType Application -ErrorAction Stop).Source
    $compiler = (Resolve-Path 'tools/bin/luau/0.748/luau-compile.exe').Path
    $lune = (Resolve-Path 'tools/bin/lune/0.11.1/lune.exe').Path

    $sources = @(Get-ChildItem -LiteralPath src -Recurse -Filter '*.luau' -File)
    foreach ($source in $sources) {
        $output = & $compiler --null $source.FullName
        if ($LASTEXITCODE -ne 0) {
            throw "Compile failed for $($source.FullName): $output"
        }
    }
    Write-Output "Compiled $($sources.Count) Luau source files."

    $suites = @(Get-ChildItem -LiteralPath tests -Filter '*.test.luau' -File)
    foreach ($suite in $suites) {
        Invoke-Checked $lune @('run', $suite.FullName)
    }
    Write-Output "$($suites.Count) local test suites passed."

    Invoke-Checked $rojo @('build', 'default.project.json', '-o', 'CitySimulator.rbxlx')

    $drawingLoaded = $false
    foreach ($assemblyName in @('System.Drawing.Common', 'System.Drawing')) {
        try {
            Add-Type -AssemblyName $assemblyName -ErrorAction Stop
            $drawingLoaded = $true
            break
        } catch {
            continue
        }
    }
    if (-not $drawingLoaded) {
        throw 'Neither System.Drawing.Common nor System.Drawing could be loaded to verify listing PNGs.'
    }
    foreach ($asset in @(@{ Name = 'icon.png'; Width = 512; Height = 512 }, @{ Name = 'thumbnail.png'; Width = 1920; Height = 1080 })) {
        $path = (Resolve-Path (Join-Path $PSScriptRoot $asset.Name)).Path
        $image = [System.Drawing.Image]::FromFile($path)
        try {
            if ($image.Width -ne $asset.Width -or $image.Height -ne $asset.Height -or
                $image.RawFormat.Guid -ne [System.Drawing.Imaging.ImageFormat]::Png.Guid) {
                throw "Expected $($asset.Name) to be a $($asset.Width)x$($asset.Height) PNG."
            }
            Write-Output "$($asset.Name): $($image.Width) × $($image.Height) PNG."
        } finally {
            $image.Dispose()
        }
    }
    Write-Output 'Local release checks passed. Roblox Studio and live services are outside this check.'
} finally {
    Pop-Location
}
