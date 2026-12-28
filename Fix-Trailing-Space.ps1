#requires -Version 5.1
<#
.SYNOPSIS
Renames a folder to remove trailing spaces from its name.

.DESCRIPTION
Fixes one or more folders in place. The folder contents are not changed and
nothing is deleted or overwritten. Use Fix-Trailing-Space.cmd to drag folders
onto the tool, or run this script directly with folder paths as arguments.

.PARAMETER Path
One or more folder paths. The Fix-Trailing-Space.cmd launcher passes dragged
folders here. If no path is given, the script prompts for paths.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Path
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function ConvertTo-ExtendedPath {
    param([Parameter(Mandatory = $true)][string]$LiteralPath)

    if ($LiteralPath.StartsWith('\\?\')) {
        return $LiteralPath
    }
    if ($LiteralPath.StartsWith('\\')) {
        return '\\?\UNC\' + $LiteralPath.Substring(2)
    }
    return '\\?\' + $LiteralPath
}

function Join-ExtendedPath {
    param(
        [Parameter(Mandatory = $true)][string]$Parent,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Leaf
    )

    $base = ConvertTo-ExtendedPath -LiteralPath $Parent
    if ($base.EndsWith([char]92)) {
        return $base + $Leaf
    }
    return $base + [char]92 + $Leaf
}

function Get-LeafName {
    param([Parameter(Mandatory = $true)][string]$LiteralPath)

    $index = $LiteralPath.LastIndexOf([char]92)
    if ($index -lt 0) {
        return $LiteralPath
    }
    return $LiteralPath.Substring($index + 1)
}

function ConvertFrom-UserText {
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ($null -eq $Text) {
        return ''
    }
    $value = $Text
    if ($value.Length -ge 2 -and $value[0] -eq [char]34 -and $value[$value.Length - 1] -eq [char]34) {
        $value = $value.Substring(1, $value.Length - 2)
    }
    return $value
}

function Get-FolderPathParts {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$InputPath)

    $value = $InputPath.Replace('/', [char]92)

    if ($value.Length -eq 0) {
        throw 'The path is empty.'
    }
    if ($value.StartsWith('\\.\')) {
        throw 'Device paths are not supported.'
    }

    # Accept extended paths, then work with normal drive or UNC form.
    if ($value.StartsWith('\\?\UNC\')) {
        $value = '\\' + $value.Substring(8)
    }
    elseif ($value.StartsWith('\\?\')) {
        $inner = $value.Substring(4)
        if ($inner -notmatch '^[A-Za-z]:\\') {
            throw 'This extended path is not supported. Use a drive or UNC path.'
        }
        $value = $inner
    }

    if ($value -match '^[A-Za-z]:\\*$') {
        throw 'This is a drive root, not a folder to fix.'
    }

    $trimmed = $value.TrimEnd([char]92)

    # UNC path: \\server\share\folder
    if ($trimmed.StartsWith('\\')) {
        $afterServer = $trimmed.Substring(2)
        $serverEnd = $afterServer.IndexOf([char]92)
        if ($serverEnd -lt 1) {
            throw 'This is not a complete UNC folder path.'
        }
        $afterShare = $afterServer.Substring($serverEnd + 1)
        $shareEnd = $afterShare.IndexOf([char]92)
        if ($shareEnd -lt 1) {
            throw 'This is a share root, not a folder to fix.'
        }
        $lastSlash = $trimmed.LastIndexOf([char]92)
        return [pscustomobject]@{
            Parent = $trimmed.Substring(0, $lastSlash)
            Leaf   = $trimmed.Substring($lastSlash + 1)
        }
    }

    # Absolute drive path: X:\folder
    if ($trimmed -match '^[A-Za-z]:\\') {
        $lastSlash = $trimmed.LastIndexOf([char]92)
        if ($lastSlash -le 2) {
            throw 'This is a drive root, not a folder to fix.'
        }
        return [pscustomobject]@{
            Parent = $trimmed.Substring(0, $lastSlash)
            Leaf   = $trimmed.Substring($lastSlash + 1)
        }
    }

    if ($trimmed -match '^[A-Za-z]:') {
        throw 'Use a full path with a backslash after the drive letter.'
    }

    # Relative path: resolve the parent part, but keep the leaf text intact.
    if ($trimmed.Length -eq 0) {
        throw 'The path is empty.'
    }
    $relativeSlash = $trimmed.LastIndexOf([char]92)
    if ($relativeSlash -lt 0) {
        $parent = (Get-Location).ProviderPath
        $leaf = $trimmed
    }
    else {
        $rawParent = $trimmed.Substring(0, $relativeSlash)
        $leaf = $trimmed.Substring($relativeSlash + 1)
        if ($rawParent.Length -eq 0) {
            $parent = [System.IO.Path]::GetPathRoot((Get-Location).ProviderPath)
        }
        else {
            $parent = [System.IO.Path]::GetFullPath($rawParent)
        }
    }
    return [pscustomobject]@{
        Parent = $parent
        Leaf   = $leaf
    }
}

function Invoke-FixFolder {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$InputText)

    $text = ConvertFrom-UserText -Text $InputText
    if ($text.Length -eq 0) {
        Write-Host '[ERROR] The path is empty. Nothing changed.'
        return $false
    }

    try {
        $parts = Get-FolderPathParts -InputPath $text
    }
    catch {
        Write-Host ('[ERROR] ' + $_.Exception.Message + ' Nothing changed.')
        return $false
    }

    try {
        $entries = [System.IO.Directory]::GetDirectories((ConvertTo-ExtendedPath -LiteralPath $parts.Parent))
    }
    catch {
        Write-Host ('[ERROR] Cannot read the parent folder [' + $parts.Parent + ']. ' + $_.Exception.Message + ' Nothing changed.')
        return $false
    }

    # Find the real folder. The dropped path can lose trailing spaces on its way here.
    $selectedLeaf = $null
    foreach ($entry in $entries) {
        $entryLeaf = Get-LeafName -LiteralPath $entry
        if ($entryLeaf -ieq $parts.Leaf) {
            $selectedLeaf = $entryLeaf
            break
        }
    }

    if ($null -eq $selectedLeaf) {
        $exactPath = Join-ExtendedPath -Parent $parts.Parent -Leaf $parts.Leaf
        if ([System.IO.File]::Exists($exactPath)) {
            Write-Host ('[SKIP] Not a folder (it is a file): [' + $parts.Leaf + ']. Nothing changed.')
            return $false
        }

        $wanted = $parts.Leaf.TrimEnd([char]32)
        $candidates = @()
        foreach ($entry in $entries) {
            $entryLeaf = Get-LeafName -LiteralPath $entry
            if ($entryLeaf -ne $entryLeaf.TrimEnd([char]32) -and $entryLeaf.TrimEnd([char]32) -ieq $wanted) {
                $candidates += $entryLeaf
            }
        }

        if ($candidates.Count -eq 1) {
            $selectedLeaf = $candidates[0]
            Write-Host ('[INFO] Matched folder with trailing space: [' + $selectedLeaf + ']')
        }
        elseif ($candidates.Count -gt 1) {
            $shown = ($candidates | ForEach-Object { '[' + $_ + ']' }) -join ', '
            Write-Host ('[ERROR] More than one folder matches [' + $wanted + '] when trailing spaces are ignored: ' + $shown + '. Nothing changed.')
            return $false
        }
        else {
            Write-Host ('[ERROR] Folder not found: [' + $text + ']. Nothing changed.')
            return $false
        }
    }

    $newLeaf = $selectedLeaf.TrimEnd([char]32)
    if ($newLeaf.Length -eq 0) {
        Write-Host ('[ERROR] The folder name is only spaces: [' + $selectedLeaf + ']. It cannot be empty. Nothing changed.')
        return $false
    }
    if ($newLeaf -ceq $selectedLeaf) {
        Write-Host ('[OK] No trailing spaces: [' + $selectedLeaf + ']. Nothing changed.')
        return $true
    }

    $sourcePath = Join-ExtendedPath -Parent $parts.Parent -Leaf $selectedLeaf
    $targetPath = Join-ExtendedPath -Parent $parts.Parent -Leaf $newLeaf
    if ([System.IO.Directory]::Exists($targetPath) -or [System.IO.File]::Exists($targetPath)) {
        Write-Host ('[ERROR] Cannot rename [' + $selectedLeaf + '] to [' + $newLeaf + ']: that name already exists in [' + $parts.Parent + ']. Nothing changed.')
        return $false
    }

    try {
        Rename-Item -LiteralPath $sourcePath -NewName $newLeaf -ErrorAction Stop
    }
    catch {
        Write-Host ('[ERROR] Could not rename [' + $selectedLeaf + '] to [' + $newLeaf + ']. ' + $_.Exception.Message)
        Write-Host '        Close programs that use the folder, check permissions, then try again. Nothing was deleted.'
        return $false
    }

    if (-not [System.IO.Directory]::Exists($targetPath)) {
        Write-Host ('[ERROR] Rename reported success, but [' + $newLeaf + '] was not found afterwards. Check the folder in [' + $parts.Parent + '].')
        return $false
    }

    Write-Host ('[FIXED] [' + $selectedLeaf + '] -> [' + $newLeaf + ']')
    Write-Host ('        Location: ' + $parts.Parent)
    return $true
}

$failed = $false

if ($null -eq $Path -or $Path.Count -eq 0) {
    Write-Host ''
    Write-Host 'Fix Trailing Space'
    Write-Host 'Renames a folder to remove trailing spaces. Contents are not changed.'
    Write-Host 'Drag the folder into this window, then press Enter. Leave the line empty to quit.'

    while ($true) {
        $line = Read-Host ("`nFolder path")
        if ($null -eq $line) {
            break
        }
        $line = $line.Trim()
        if ($line.Length -eq 0) {
            break
        }
        $ok = Invoke-FixFolder -InputText $line
        if (-not $ok) {
            $failed = $true
        }
    }

    if ($failed) { exit 1 }
    exit 0
}

foreach ($item in $Path) {
    $ok = Invoke-FixFolder -InputText $item
    if (-not $ok) {
        $failed = $true
    }
}

if ($failed) { exit 1 }
exit 0
