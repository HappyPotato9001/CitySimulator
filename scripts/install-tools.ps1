# Install only the four archives identified by the checked-in lock.
[CmdletBinding()]
param([switch]$Download)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$cache = Join-Path $root 'tools/downloads'
$target = Join-Path $root '.tools'
$allow = @{
    'stylua-windows-x86_64.zip' = @('stylua.exe')
    'selene-0.32.0-windows.zip' = @('selene.exe')
    'luau-windows.zip' = @('luau.exe','luau-analyze.exe','luau-ast.exe','luau-compile.exe')
    'lune-0.11.1-windows-x86_64.zip' = @('lune.exe')
}
$rows = @(Select-String -Path (Join-Path $target 'tools.lock.md') -Pattern 'https://github\.com/[^ |]+\.zip')
if ($rows.Count -ne 4) { throw 'Expected four locked archives.' }
New-Item -ItemType Directory -Path $cache -Force | Out-Null
$verified = @()
foreach ($row in $rows) {
    $url = $row.Matches[0].Value
    $name = [IO.Path]::GetFileName($url)
    $path = Join-Path $cache $name
    if (!$allow.ContainsKey($name)) { throw "Unexpected archive $name" }
    if (!(Test-Path -LiteralPath $path)) {
        if (!$Download) { throw "Missing cached archive $name" }
        Invoke-WebRequest -Uri $url -OutFile $path
    }
    $digest = [regex]::Match($row.Line, '[a-f0-9]{64}').Value
    if ((Get-FileHash -LiteralPath $path).Hash -ne $digest) {
        Remove-Item -LiteralPath $path
        throw "Hash mismatch for $name. Stopped."
    }
    $entries = @(tar -tf $path)
    if ($LASTEXITCODE -ne 0 -or (Compare-Object $allow[$name] $entries)) { throw "Unexpected contents in $name" }
    Write-Output "$name $digest"
    $entries | Write-Output
    $verified += $path
}
foreach ($path in $verified) { Expand-Archive -LiteralPath $path -DestinationPath $target -Force }
