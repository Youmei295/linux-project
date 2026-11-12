#requires -Version 5.1
<#
.SYNOPSIS
Attach one NEW 12 GiB dynamic VDI to an existing, powered-off lab VM.
.DESCRIPTION
Preserves the OS disk and snapshots. Never formats guest disks, starts the VM,
replaces an existing file, or attaches an existing disk. Repeated creation fails.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('lab-svc', 'lab-bak')][string]$Name,
    [Parameter(Mandatory)][guid]$ExpectedVmId,
    [string]$VmRoot = 'D:\linux-project-vms',
    [string]$VBoxManage = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe',
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Invoke-VBox {
    param([string[]]$Arguments)
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $captured = & $VBoxManage @Arguments 2>&1
    $result = $LASTEXITCODE
    $ErrorActionPreference = $savedPreference
    if ($result -ne 0) { throw "VBoxManage failed: $($captured -join [Environment]::NewLine)" }
    $captured | ForEach-Object { $_.ToString() }
}

if (-not (Test-Path -LiteralPath $VBoxManage -PathType Leaf)) { throw 'VBoxManage not found.' }
$VmRoot = (Resolve-Path -LiteralPath $VmRoot).Path.TrimEnd('\')
$vmDirectory = (Resolve-Path -LiteralPath (Join-Path $VmRoot $Name)).Path
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
if ($vmDirectory.Equals($repoRoot, [StringComparison]::OrdinalIgnoreCase) -or
    $vmDirectory.StartsWith($repoRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'VM storage must be outside the Git repository.'
}
foreach ($directory in @($VmRoot, $vmDirectory)) {
    if ((Get-Item -LiteralPath $directory).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing a linked VM storage directory: $directory"
    }
}
$info = @{}
foreach ($line in @(Invoke-VBox @('showvminfo', $Name, '--machinereadable'))) {
    if ($line -match '^([^=]+)="(.*)"$') {
        $info[$matches[1].Trim('"')] = $matches[2].Replace('\\', '\')
    }
}
if ($info['UUID'] -ne $ExpectedVmId.ToString()) { throw 'VM UUID mismatch. Nothing changed.' }
if ($info['VMState'] -ne 'poweroff') { throw 'Shut down the VM cleanly first.' }
$expectedConfig = Join-Path $vmDirectory "$Name.vbox"
if ($info['CfgFile'] -ne $expectedConfig) { throw 'VM configuration is outside the expected directory.' }
if ($info['storagecontrollername0'] -ne 'SATA' -or $info['storagecontrollertype0'] -ne 'IntelAhci') {
    throw 'Expected the lab SATA controller.'
}
if (-not $info.ContainsKey('SATA-0-0') -or $info['SATA-0-0'] -in @('none', 'emptydrive')) {
    throw 'Expected an existing OS disk on SATA port 0.'
}
if ($info.ContainsKey('SATA-2-0') -and $info['SATA-2-0'] -notin @('none', 'emptydrive')) {
    throw 'SATA port 2 is already occupied. No existing attachment will be replaced.'
}
$diskPath = Join-Path $vmDirectory "$Name-data.vdi"
if (Test-Path -LiteralPath $diskPath) { throw "Disk path already exists: $diskPath. No overwrite." }
$osDiskBefore = $info['SATA-0-0']
Write-Output "Validated $Name ($ExpectedVmId): new 12288 MiB dynamic VDI at $diskPath, SATA port 2."
if ($CheckOnly) { return }

Invoke-VBox @('createmedium', 'disk', '--filename', $diskPath, '--size', '12288', '--format', 'VDI', '--variant', 'Standard')
# Do not shrink a controller if it already has more ports.
if ([int]$info['storagecontrollerportcount0'] -lt 3) {
    Invoke-VBox @('storagectl', $Name, '--name', 'SATA', '--portcount', '3')
}
Invoke-VBox @('storageattach', $Name, '--storagectl', 'SATA', '--port', '2', '--device', '0', '--type', 'hdd', '--medium', $diskPath)
$after = @(Invoke-VBox @('showvminfo', $Name, '--machinereadable'))
$osAfterLine = $after | Where-Object { $_ -match '^"SATA-0-0"=' }
if (-not $osAfterLine -or (($osAfterLine -replace '^"SATA-0-0"="|"$', '').Replace('\\', '\')) -ne $osDiskBefore) {
    throw 'OS disk attachment verification failed; inspect VM before starting.'
}
Invoke-VBox @('showmediuminfo', 'disk', $diskPath)
Write-Output 'Guest disk is still blank. Verify guest by-id/serial/size before initializing with 02-disk-mount.sh.'
