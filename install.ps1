# Install credits-wallet.exe and credits-node.exe for the current user.
# Writes the user PATH and CREDITS_HOME under HKCU:\Environment. No elevation.

[CmdletBinding()]
param(
    [string]$Prefix = $(Join-Path $env:LOCALAPPDATA 'Credits\bin'),
    [switch]$StartNode,
    [switch]$SkipBuild,
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
$CreditsHome = Join-Path $env:LOCALAPPDATA 'Credits'

function ConvertTo-ComparablePath {
    param([AllowEmptyString()][string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        return ''
    }
    $trimmed = $Path.Trim().Trim('"')
    $expanded = [Environment]::ExpandEnvironmentVariables($trimmed)
    return $expanded.TrimEnd('\', '/')
}

function Split-PathList {
    param([AllowEmptyString()][string]$PathList)
    $result = @()
    if (-not [string]::IsNullOrWhiteSpace($PathList)) {
        foreach ($part in ($PathList.Split(';'))) {
            $trimmed = $part.Trim()
            if ($trimmed.Length -gt 0) {
                $result += $trimmed
            }
        }
    }
    return ,$result
}

function Test-PathListContainsPrefix {
    param(
        [AllowEmptyString()][string]$PathList,
        [Parameter(Mandatory = $true)][string]$InstallPrefix
    )
    $target = ConvertTo-ComparablePath $InstallPrefix
    foreach ($entry in (Split-PathList $PathList)) {
        if ((ConvertTo-ComparablePath $entry) -eq $target) {
            return $true
        }
    }
    return $false
}

function Add-PrefixToPathList {
    param(
        [AllowEmptyString()][string]$PathList,
        [Parameter(Mandatory = $true)][string]$InstallPrefix
    )
    if (Test-PathListContainsPrefix -PathList $PathList -InstallPrefix $InstallPrefix) {
        return $PathList
    }
    if ([string]::IsNullOrWhiteSpace($PathList)) {
        return $InstallPrefix
    }
    return ($PathList.TrimEnd(';') + ';' + $InstallPrefix)
}

function Remove-PrefixFromPathList {
    param(
        [AllowEmptyString()][string]$PathList,
        [Parameter(Mandatory = $true)][string]$InstallPrefix
    )
    $target = ConvertTo-ComparablePath $InstallPrefix
    $removed = $false
    $kept = @()
    foreach ($entry in (Split-PathList $PathList)) {
        if ((ConvertTo-ComparablePath $entry) -eq $target) {
            $removed = $true
        } else {
            $kept += $entry
        }
    }
    if (-not $removed) {
        return $PathList
    }
    return ($kept -join ';')
}

function Get-UserEnvironmentRaw {
    param([Parameter(Mandatory = $true)][string]$Name)
    $item = Get-Item -LiteralPath 'HKCU:\Environment'
    $options = [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
    $value = $item.GetValue($Name, $null, $options)
    if ($null -eq $value) {
        return $null
    }
    return [string]$value
}

function Set-UserEnvironmentRaw {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value,
        [Parameter(Mandatory = $true)][ValidateSet('String', 'ExpandString')][string]$Kind
    )
    if ($Kind -eq 'ExpandString') {
        Set-ItemProperty -LiteralPath 'HKCU:\Environment' -Name $Name -Value $Value -Type ExpandString
    } else {
        Set-ItemProperty -LiteralPath 'HKCU:\Environment' -Name $Name -Value $Value -Type String
    }
}

function Send-EnvironmentSettingChange {
    try {
        if (-not ('Win32.Native' -as [type])) {
            Add-Type -Namespace Win32 -Name Native -MemberDefinition @'
  [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
  public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
        }
        $HWND_BROADCAST = [IntPtr]0xffff
        $WM_SETTINGCHANGE = 0x001A
        $result = [UIntPtr]::Zero
        [void][Win32.Native]::SendMessageTimeout($HWND_BROADCAST, $WM_SETTINGCHANGE, [UIntPtr]::Zero, "Environment", 2, 5000, [ref]$result)
    } catch {
        Write-Host "The registry is updated. A new terminal window will see the commands."
    }
}

function Resolve-InstallPrefix {
    param([Parameter(Mandatory = $true)][string]$Requested)
    if ([string]::IsNullOrWhiteSpace($Requested)) {
        throw "Prefix is empty. Pass -Prefix with the directory that should hold credits-wallet.exe and credits-node.exe."
    }
    $full = $Requested
    if (-not [System.IO.Path]::IsPathRooted($full)) {
        $full = Join-Path (Get-Location).Path $full
    }
    return [System.IO.Path]::GetFullPath($full)
}

function Invoke-ReleaseBuild {
    Push-Location -LiteralPath $RepoRoot
    try {
        & cargo build --release -p credits-wallet -p credits-node
        if ($LASTEXITCODE -ne 0) {
            throw "cargo build --release -p credits-wallet -p credits-node failed with exit code $LASTEXITCODE."
        }
    } finally {
        Pop-Location
    }
}

function Copy-ReleasePrograms {
    param([Parameter(Mandatory = $true)][string]$InstallPrefix)
    $releaseDir = Join-Path $RepoRoot 'target\release'
    $walletBuilt = Join-Path $releaseDir 'credits-wallet.exe'
    $nodeBuilt = Join-Path $releaseDir 'credits-node.exe'
    $missing = @()
    if (-not (Test-Path -LiteralPath $walletBuilt)) {
        $missing += $walletBuilt
    }
    if (-not (Test-Path -LiteralPath $nodeBuilt)) {
        $missing += $nodeBuilt
    }
    if ($missing.Count -gt 0) {
        throw ("Missing release program(s): " + ($missing -join '; ') + ". Expected credits-wallet.exe and credits-node.exe in target\release. Build them from this repository, or omit -SkipBuild.")
    }
    if (-not (Test-Path -LiteralPath $InstallPrefix)) {
        New-Item -ItemType Directory -Path $InstallPrefix -Force | Out-Null
    }
    Copy-Item -LiteralPath $walletBuilt -Destination (Join-Path $InstallPrefix 'credits-wallet.exe') -Force
    Copy-Item -LiteralPath $nodeBuilt -Destination (Join-Path $InstallPrefix 'credits-node.exe') -Force
}

function Update-UserPath {
    param(
        [Parameter(Mandatory = $true)][string]$InstallPrefix,
        [Parameter(Mandatory = $true)][ValidateSet('Add', 'Remove')][string]$Action
    )
    $current = Get-UserEnvironmentRaw -Name 'Path'
    if ($null -eq $current) {
        $current = ''
    }
    if ($Action -eq 'Add') {
        $updated = Add-PrefixToPathList -PathList $current -InstallPrefix $InstallPrefix
    } else {
        $updated = Remove-PrefixFromPathList -PathList $current -InstallPrefix $InstallPrefix
    }
    if ($updated -ne $current) {
        Set-UserEnvironmentRaw -Name 'Path' -Value $updated -Kind ExpandString
    }
    return ($updated -ne $current)
}

function Ensure-CreditsHome {
    param([Parameter(Mandatory = $true)][string]$Home)
    $existing = Get-UserEnvironmentRaw -Name 'CREDITS_HOME'
    if (-not [string]::IsNullOrWhiteSpace($existing)) {
        Write-Host "CREDITS_HOME is already set."
        return
    }
    Set-UserEnvironmentRaw -Name 'CREDITS_HOME' -Value $Home -Kind String
    Write-Host "Set CREDITS_HOME to $Home."
}

function Stop-InstalledNode {
    param([Parameter(Mandatory = $true)][string]$InstallPrefix)
    $nodeExe = Join-Path $InstallPrefix 'credits-node.exe'
    if (-not (Test-Path -LiteralPath $nodeExe)) {
        return
    }
    & $nodeExe stop
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "credits-node stop exited with code $LASTEXITCODE. Continuing uninstall."
    }
}

function Remove-InstalledPrograms {
    param([Parameter(Mandatory = $true)][string]$InstallPrefix)
    foreach ($name in @('credits-wallet.exe', 'credits-node.exe')) {
        $installed = Join-Path $InstallPrefix $name
        if (Test-Path -LiteralPath $installed) {
            Remove-Item -LiteralPath $installed -Force
            Write-Host "Removed $installed."
        } else {
            Write-Host "$name is not in $InstallPrefix."
        }
    }
}

function Install-CreditsTextPrograms {
    $installPrefix = Resolve-InstallPrefix $Prefix
    if (-not $SkipBuild) {
        Invoke-ReleaseBuild
    }
    Copy-ReleasePrograms -InstallPrefix $installPrefix
    Update-UserPath -InstallPrefix $installPrefix -Action Add | Out-Null
    Ensure-CreditsHome -Home $CreditsHome
    Send-EnvironmentSettingChange
    Write-Host "Installed credits-wallet.exe and credits-node.exe to $installPrefix."
    Write-Host "credits-wallet and credits-node are on PATH."
    Write-Host "Closing the credits-node window does not stop the node. credits-node stop does."
    if ($StartNode) {
        $nodeExe = Join-Path $installPrefix 'credits-node.exe'
        & $nodeExe start
        if ($LASTEXITCODE -ne 0) {
            throw "credits-node start failed with exit code $LASTEXITCODE."
        }
    }
}

function Uninstall-CreditsTextPrograms {
    $installPrefix = Resolve-InstallPrefix $Prefix
    Stop-InstalledNode -InstallPrefix $installPrefix
    Remove-InstalledPrograms -InstallPrefix $installPrefix
    $removed = Update-UserPath -InstallPrefix $installPrefix -Action Remove
    Send-EnvironmentSettingChange
    if ($removed) {
        Write-Host "Removed $installPrefix from the user PATH."
    } else {
        Write-Host "$installPrefix was not on the user PATH."
    }
    Write-Host "Wallet and node data were left in place."
}

if ($MyInvocation.InvocationName -ne '.') {
    if ($Uninstall) {
        Uninstall-CreditsTextPrograms
    } else {
        Install-CreditsTextPrograms
    }
}
