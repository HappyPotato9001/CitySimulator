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

    Add-Type -AssemblyName System.Drawing.Common
    foreach ($asset in @(@{ Name = 'icon.png'; Width = 512; Height = 512 }, @{ Name = 'thumbnail.png'; Width = 1920; Height = 1080 })) {
        $path = (Resolve-Path (Join-Path $PSScriptRoot $asset.Name)).Path
        $image = [Drawing.Image]::FromFile($path)
        try {
            if ($image.Width -ne $asset.Width -or $image.Height -ne $asset.Height -or
                $image.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Png.Guid) {
                throw "Unexpected format or dimensions for $($asset.Name)."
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
