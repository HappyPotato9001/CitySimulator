$ErrorActionPreference = 'Stop'

$toolsRoot = $PSScriptRoot
$downloadRoot = Join-Path $toolsRoot 'downloads'
$binaryRoot = Join-Path $toolsRoot 'bin'
[System.IO.Directory]::CreateDirectory($downloadRoot) | Out-Null
[System.IO.Directory]::CreateDirectory($binaryRoot) | Out-Null

$archives = @(
	@{
		Name = 'stylua-windows-x86_64.zip'
		Url = 'https://github.com/JohnnyMorganz/StyLua/releases/download/v2.6.0/stylua-windows-x86_64.zip'
		Sha256 = 'fd13b4014e3b779c244bbc03f2c282e357f15bc526de6a6fa5ecbc447538313c'
		Destination = Join-Path $binaryRoot 'stylua/2.6.0'
	}
	@{
		Name = 'selene-0.32.0-windows.zip'
		Url = 'https://github.com/Kampfkarren/selene/releases/download/0.32.0/selene-0.32.0-windows.zip'
		Sha256 = 'c8b693de81d0ddc11490d8e1170dd98d775c2b21431144bd8286f738ef416109'
		Destination = Join-Path $binaryRoot 'selene/0.32.0'
	}
	@{
		Name = 'luau-windows.zip'
		Url = 'https://github.com/luau-lang/luau/releases/download/0.748/luau-windows.zip'
		Sha256 = '072b06454fb0fa5c355a6aaae361a01c4d35d120a37d0fe4fd1a880a9ffebeab'
		Destination = Join-Path $binaryRoot 'luau/0.748'
	}
	@{
		Name = 'lune-0.11.1-windows-x86_64.zip'
		Url = 'https://github.com/lune-org/lune/releases/download/v0.11.1/lune-0.11.1-windows-x86_64.zip'
		Sha256 = '83f1dc29d9e35c494907521f2ca6561f6c204fdf6f1b06525d2e9fdd1e6b4301'
		Destination = Join-Path $binaryRoot 'lune/0.11.1'
	}
)

$verifiedArchives = [System.Collections.Generic.List[object]]::new()
foreach ($tool in $archives) {
	$archivePath = Join-Path $downloadRoot $tool.Name
	Write-Output "Downloading $($tool.Name) from its locked official release URL"
	Invoke-WebRequest -Uri $tool.Url -OutFile $archivePath
	$actualHash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
	if ($actualHash -ne $tool.Sha256) {
		Remove-Item -LiteralPath $archivePath -Force
		throw "SHA-256 mismatch for $($tool.Name); the downloaded archive was deleted and the installer stopped. Do not retry from another source."
	}
	Write-Output "Verified SHA-256 for $($tool.Name): $actualHash"
	$tool.ArchivePath = $archivePath
	$verifiedArchives.Add($tool)
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$scriptExtensions = @('.ps1', '.psm1', '.bat', '.cmd', '.sh', '.py', '.js', '.vbs')
foreach ($tool in $verifiedArchives) {
	$zip = [System.IO.Compression.ZipFile]::OpenRead($tool.ArchivePath)
	try {
		$entryNames = @($zip.Entries | ForEach-Object { $_.FullName })
		Write-Output "Archive contents for $($tool.Name):"
		$entryNames | ForEach-Object { Write-Output "  $_" }
		$scriptEntries = @($zip.Entries | Where-Object {
			$scriptExtensions -contains [System.IO.Path]::GetExtension($_.FullName).ToLowerInvariant()
		})
		if ($scriptEntries.Count -gt 0) {
			throw "Script files found in $($tool.Name): $($scriptEntries.FullName -join ', '). Nothing has been extracted; inspect scripts before continuing."
		}
	}
	finally {
		$zip.Dispose()
	}
}

foreach ($tool in $verifiedArchives) {
	Expand-Archive -LiteralPath $tool.ArchivePath -DestinationPath $tool.Destination -Force
	$executables = @(Get-ChildItem -LiteralPath $tool.Destination -Recurse -File -Filter '*.exe')
	if ($executables.Count -eq 0) {
		throw "No executable found after extracting $($tool.Name); inspect the archive and stop."
	}
	Write-Output "Extracted $($tool.Name) to $($tool.Destination)"
}

Write-Output 'All four tool archives passed checksum checks and were extracted into tools/bin. No downloaded script was executed.'
