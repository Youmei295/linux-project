#requires -Version 5.1
<#
.SYNOPSIS
Prepare one NEW VirtualBox Ubuntu 22.04.5 VM. Does not start or replace a VM.
.EXAMPLE
.\New-LabVM.ps1 -Name lab-svc -IsoPath C:\ISO\ubuntu-22.04.5-live-server-amd64.iso -SshPublicKeyPath D:\lab-private\id_ed25519.pub -PasswordFile D:\lab-private\admin-password.txt
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('lab-svc', 'lab-bak')][string]$Name,
    [Parameter(Mandatory)][string]$IsoPath,
    [Parameter(Mandatory)][string]$SshPublicKeyPath,
    [Parameter(Mandatory)][string]$PasswordFile,
    [string]$VmRoot = 'D:\linux-project-vms',
    [string]$VBoxManage = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe',
    [ValidateRange(1536, 8192)][int]$InstallMemoryMB = 2048,
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Invoke-VBox {
    param([string[]]$Arguments)
    # Unattended install prints passwords even when a password FILE is used.
    # Capture all output, and never emit it for that subcommand.
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $captured = & $VBoxManage @Arguments 2>&1
    $result = $LASTEXITCODE
    $ErrorActionPreference = $savedPreference
    if ($result -ne 0) {
        if ($Arguments[0] -eq 'unattended') {
            throw "VBoxManage unattended failed (exit $result). Output withheld because it can contain credentials; VM retained for inspection."
        }
        throw "VBoxManage $($Arguments[0]) failed: $($captured -join [Environment]::NewLine)"
    }
    if ($Arguments[0] -ne 'unattended') { $captured }
}

if (-not (Test-Path -LiteralPath $VBoxManage -PathType Leaf)) { throw 'VBoxManage not found.' }
$IsoPath = (Resolve-Path -LiteralPath $IsoPath).Path
$SshPublicKeyPath = (Resolve-Path -LiteralPath $SshPublicKeyPath).Path
$PasswordFile = (Resolve-Path -LiteralPath $PasswordFile).Path
$VmRoot = [IO.Path]::GetFullPath($VmRoot).TrimEnd('\')
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
foreach ($privatePath in @($VmRoot, $PasswordFile)) {
    if ($privatePath.Equals($repoRoot, [StringComparison]::OrdinalIgnoreCase) -or
        $privatePath.StartsWith($repoRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'VM files and credentials must be outside the Git repository.'
    }
}
$vmDirectory = Join-Path $VmRoot $Name
if (Test-Path -LiteralPath $vmDirectory) { throw "Path already exists: $vmDirectory. No overwrite is allowed." }
$registered = @(Invoke-VBox @('list', 'vms'))
if ($registered | Where-Object { $_ -match ('^"' + [regex]::Escape($Name) + '" ') }) {
    throw "VM $Name is already registered. No existing VM will be modified."
}
$publicKey = [IO.File]::ReadAllText($SshPublicKeyPath).Trim()
if ($publicKey -notmatch '^ssh-ed25519 [A-Za-z0-9+/]+={0,2}( [^\r\n]*)?$') {
    throw 'Provide a single OpenSSH Ed25519 public key.'
}
# Keep only key type + data: an arbitrary comment must not enter YAML.
$publicKey = ($publicKey -split ' ')[0..1] -join ' '
if ((Get-Item -LiteralPath $PasswordFile).Length -eq 0) { throw 'Password file is empty.' }
$expectedHash = '9BC6028870AEF3F74F4E16B900008179E78B130E6B0B9A140635434A46AA98B0'
# Official source: https://releases.ubuntu.com/22.04.5/SHA256SUMS
Write-Host 'Verifying Ubuntu Server 22.04.5 ISO SHA-256...'
if ((Get-FileHash -LiteralPath $IsoPath -Algorithm SHA256).Hash -ne $expectedHash) {
    throw 'ISO does not match the official Ubuntu Server 22.04.5 amd64 checksum.'
}
$hostOnlyInfo = (Invoke-VBox @('list', 'hostonlyifs')) -join "`n"
$adapterName = $null
foreach ($block in ($hostOnlyInfo -split '(?:\r?\n){2,}')) {
    if ($block -match '(?m)^IPAddress:\s+192\.168\.56\.1\s*$' -and
        $block -match '(?m)^NetworkMask:\s+255\.255\.255\.0\s*$') {
        $adapterName = [regex]::Match($block, '(?m)^Name:\s+(.+)$').Groups[1].Value.Trim()
        break
    }
}
if (-not $adapterName) { throw 'Create a VirtualBox Host-only adapter at 192.168.56.1/24 first.' }
$address = if ($Name -eq 'lab-svc') { '192.168.56.10' } else { '192.168.56.11' }
if (Test-Connection -ComputerName $address -Count 1 -Quiet -ErrorAction SilentlyContinue) {
    throw "$address already responds. Resolve the IP conflict before proceeding."
}
Write-Host "Validated $Name -> $address; adapter: $adapterName; disk: $vmDirectory"
if ($CheckOnly) { return }

New-Item -ItemType Directory -Path $VmRoot -Force | Out-Null
Invoke-VBox @('createvm', '--name', $Name, '--ostype', 'Ubuntu22_LTS_64', '--basefolder', $VmRoot, '--register') | Out-Null
Invoke-VBox @('modifyvm', $Name, '--memory', "$InstallMemoryMB", '--cpus', '1', '--ioapic', 'on',
    '--graphicscontroller', 'vmsvga', '--vram', '16', '--audio-enabled', 'off',
    '--nic1', 'nat', '--nictype1', '82540EM', '--cableconnected1', 'on',
    '--nic2', 'hostonly', '--hostonlyadapter2', $adapterName, '--nictype2', '82540EM', '--cableconnected2', 'on',
    '--boot1', 'dvd', '--boot2', 'disk', '--boot3', 'none', '--boot4', 'none') | Out-Null
$disk = Join-Path $vmDirectory "$Name.vdi"
Invoke-VBox @('createmedium', 'disk', '--filename', $disk, '--size', '20480', '--format', 'VDI', '--variant', 'Standard') | Out-Null
Invoke-VBox @('storagectl', $Name, '--name', 'SATA', '--add', 'sata', '--controller', 'IntelAhci', '--portcount', '2', '--bootable', 'on') | Out-Null
Invoke-VBox @('storageattach', $Name, '--storagectl', 'SATA', '--port', '0', '--device', '0', '--type', 'hdd', '--medium', $disk) | Out-Null
Invoke-VBox @('storageattach', $Name, '--storagectl', 'SATA', '--port', '1', '--device', '0', '--type', 'dvddrive', '--medium', 'emptydrive') | Out-Null

$installDirectory = Join-Path $vmDirectory 'private-install'
New-Item -ItemType Directory -Path $installDirectory | Out-Null
# Protect generated unattended media (which include password hashes).
$acl = New-Object System.Security.AccessControl.DirectorySecurity
$acl.SetAccessRuleProtection($true, $false)
$identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
foreach ($principal in @($identity, 'NT AUTHORITY\SYSTEM')) {
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($principal, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
    $acl.AddAccessRule($rule)
}
Set-Acl -LiteralPath $installDirectory -AclObject $acl
$template = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'autoinstall.yaml.tpl'))
$template = $template.Replace('__SSH_PUBLIC_KEY__', $publicKey).Replace('__LAB_IP__', $address)
$templatePath = Join-Path $installDirectory 'autoinstall.yaml'
[IO.File]::WriteAllText($templatePath, $template.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding($false)))
$installArgs = @('unattended', 'install', $Name, "--iso=$IsoPath", '--user=admin',
    "--user-password-file=$PasswordFile", '--full-user-name=Lab Administrator', "--hostname=$Name.lab",
    '--locale=en_US', '--country=VN', '--time-zone=Asia/Ho_Chi_Minh',
    '--no-install-additions', '--no-install-txs', "--script-template=$templatePath",
    "--auxiliary-base-path=$(Join-Path $installDirectory 'install-')", '--start-vm=none')
Invoke-VBox ($installArgs + '--dry-run')
Invoke-VBox $installArgs
Write-Host "Prepared $Name. Start HEADLESS manually; install only one VM at a time."
Write-Host "VBoxManage startvm $Name --type headless"
Write-Host 'Installer powers off. Detach installation media, boot from disk, verify networking and reboot before taking base-clean.'
