#Requires -RunAsAdministrator
#Requires -Modules Hyper-V
# Creates a Hyper-V VM for testing windows/install.ps1 and windows/user.ps1 on a
# fresh Windows 11. Nested virtualization is on, so WSL works inside the VM.
#
# Usage (elevated PowerShell on the host):
#   pwsh -ExecutionPolicy Bypass -File new-windows-test-vm.ps1 -IsoPath C:\path\to\Win11.iso
param(
    [Parameter(Mandatory)]
    [string]$IsoPath,
    [string]$Name = 'shell-test-win11',
    [string]$VMDirectory = 'C:\Hyper-V\shell-test-win11',
    [int]$MemoryGB = 8,
    [int]$ProcessorCount = 4,
    [int]$DiskGB = 80,
    [string]$SwitchName = 'Default Switch'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $IsoPath)) {
    throw "ISO not found: $IsoPath"
}
if (Get-VM -Name $Name -ErrorAction SilentlyContinue) {
    throw "A VM named '$Name' already exists. Remove it or pass -Name."
}
if (-not (Get-VMSwitch -Name $SwitchName -ErrorAction SilentlyContinue)) {
    throw "Virtual switch '$SwitchName' not found. Pass -SwitchName with one of: $((Get-VMSwitch).Name -join ', ')"
}

New-Item -ItemType Directory -Force $VMDirectory | Out-Null
$vhdPath = Join-Path $VMDirectory "$Name.vhdx"

Write-Host ">>> Creating VM $Name..." -ForegroundColor Cyan
New-VM -Name $Name -Generation 2 -Path $VMDirectory `
    -MemoryStartupBytes ($MemoryGB * 1GB) `
    -NewVHDPath $vhdPath -NewVHDSizeBytes ($DiskGB * 1GB) `
    -SwitchName $SwitchName | Out-Null

# Nested virtualization (needed for WSL 2 in the VM) does not work with dynamic memory
Set-VMMemory -VMName $Name -DynamicMemoryEnabled $false
Set-VMProcessor -VMName $Name -Count $ProcessorCount -ExposeVirtualizationExtensions $true
# Lets traffic from WSL inside the VM reach the network
Get-VMNetworkAdapter -VMName $Name | Set-VMNetworkAdapter -MacAddressSpoofing On

# Windows 11 requires Secure Boot and a TPM
Set-VMFirmware -VMName $Name -SecureBootTemplate MicrosoftWindows
Set-VMKeyProtector -VMName $Name -NewLocalKeyProtector
Enable-VMTPM -VMName $Name

$dvd = Add-VMDvdDrive -VMName $Name -Path $IsoPath -Passthru
Set-VMFirmware -VMName $Name -FirstBootDevice $dvd

# Checkpoints are taken by hand, e.g. "fresh" right after the Windows setup
Set-VM -Name $Name -AutomaticCheckpointsEnabled $false

Write-Host ">>> VM $Name created in $VMDirectory" -ForegroundColor Green
Write-Host "    Start it with: Start-VM $Name; vmconnect localhost $Name"
Write-Host "    Press a key at 'Press any key to boot from CD or DVD' to start the Windows setup."
