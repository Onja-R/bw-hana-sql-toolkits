<#
.SYNOPSIS
	Renames all files in a path to lowercase.
.EXAMPLE
	.\Lowercase.ps1 -Path "C:\MyFolder"		   # top-level files only
	.\Lowercase.ps1 -Path "C:\MyFolder" -Recurse  # include subdirectories
	.\Lowercase.ps1 -Path "C:\MyFolder" -WhatIf   # dry run (preview only)
#>

[CmdletBinding(SupportsShouldProcess)]
param(
	[Parameter(Mandatory = $true)]
	[ValidateScript({ Test-Path $_ -PathType Container })]
	[string]$Path,

	[switch]$Recurse
)

$files = Get-ChildItem -LiteralPath $Path -Recurse:$Recurse -Force -File

foreach ($file in $files) {
	$lowerName = $file.Name.ToLowerInvariant()

	if ($file.Name -ceq $lowerName) { continue }

	$newPath = Join-Path $file.DirectoryName $lowerName

	# Collision reelle : un AUTRE fichier du meme dossier porte deja le nom cible
	$collision = $files | Where-Object {
		$_.DirectoryName -eq $file.DirectoryName -and
		$_.FullName -cne $file.FullName -and
		$_.Name -ceq $lowerName
	} | Select-Object -First 1

	if ($collision) {
		Write-Warning "SKIP (collision) : $($file.FullName) -> $newPath"
		continue
	}

	if ($PSCmdlet.ShouldProcess($file.FullName, "Rename to '$lowerName'")) {
		# Etape 1 : nom temporaire unique
		$tempName = "$($file.Name).$([guid]::NewGuid().ToString('N')).tmprn"
		$tempPath = Join-Path $file.DirectoryName $tempName

		try {
			Rename-Item -LiteralPath $file.FullName -NewName $tempName -Force -ErrorAction Stop
			# Etape 2 : nom final en minuscules
			Rename-Item -LiteralPath $tempPath -NewName $lowerName -Force -ErrorAction Stop
			Write-Host "Renamed: $($file.FullName) -> $newPath"
		}
		catch {
			Write-Warning "ECHEC : $($file.FullName) : $($_.Exception.Message)"
			# Restauration si le fichier est reste sous le nom temporaire
			if (Test-Path -LiteralPath $tempPath) {
				Rename-Item -LiteralPath $tempPath -NewName $file.Name -Force -ErrorAction SilentlyContinue
			}
		}
	}
}