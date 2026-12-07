[CmdletBinding()]
param(
  [string]$KeyPath
)

$ErrorActionPreference = 'Stop'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  throw 'Run this script from an elevated PowerShell window.'
}

$capabilityName = 'OpenSSH.Client~~~~0.0.1.0'
$capability = Get-WindowsCapability -Online -Name $capabilityName
if ($capability.State -ne 'Installed') {
  Add-WindowsCapability -Online -Name $capabilityName | Out-Null
  $capability = Get-WindowsCapability -Online -Name $capabilityName
  if ($capability.State -ne 'Installed') {
    throw "Failed to install Windows capability $capabilityName."
  }
}

$relay = Get-Command npiperelay.exe -ErrorAction SilentlyContinue
if (-not $relay) {
  $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
  if (-not $winget) {
    throw 'winget is required to install npiperelay. Install App Installer from the Microsoft Store, then rerun this script.'
  }

  & $winget.Source install --id albertony.npiperelay --exact --accept-source-agreements --accept-package-agreements
  if ($LASTEXITCODE -ne 0) {
    throw "winget failed to install npiperelay (exit code $LASTEXITCODE)."
  }

  $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
  $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $env:Path = "$machinePath;$userPath;$env:Path"
  $relay = Get-Command npiperelay.exe -ErrorAction SilentlyContinue
}

if (-not $relay) {
  $wingetPackages = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
  $relay = Get-ChildItem -Path (Join-Path $wingetPackages 'albertony.npiperelay*') `
    -Filter npiperelay.exe -File -Recurse -ErrorAction SilentlyContinue |
    Select-Object -First 1

  if ($relay) {
    $relayDirectory = Split-Path $relay.FullName
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $pathEntries = @($userPath -split ';' | Where-Object { $_ })
    if ($pathEntries -notcontains $relayDirectory) {
      $pathEntries += $relayDirectory
      [Environment]::SetEnvironmentVariable('Path', ($pathEntries -join ';'), 'User')
    }
    $env:Path = "$env:Path;$relayDirectory"
  }
}

if (-not (Get-Command npiperelay.exe -ErrorAction SilentlyContinue)) {
  throw 'npiperelay.exe was installed but could not be found. Check the WinGet package and Windows PATH.'
}

$sshAdd = Get-Command ssh-add.exe -ErrorAction SilentlyContinue
if (-not $sshAdd) {
  throw 'OpenSSH Client is installed, but ssh-add.exe could not be found.'
}

Set-Service -Name ssh-agent -StartupType Automatic
Start-Service -Name ssh-agent
(Get-Service -Name ssh-agent).WaitForStatus('Running', [TimeSpan]::FromSeconds(15))

if ($KeyPath) {
  if (-not (Test-Path -LiteralPath $KeyPath -PathType Leaf)) {
    throw "SSH key not found: $KeyPath"
  }
  & $sshAdd.Source $KeyPath
  if ($LASTEXITCODE -ne 0) {
    throw "ssh-add failed (exit code $LASTEXITCODE)."
  }
}

Write-Host 'Windows OpenSSH agent is installed, set to start automatically, and running.'
Write-Host "npiperelay.exe: $((Get-Command npiperelay.exe).Source)"
if ($KeyPath) {
  Write-Host "Loaded key: $KeyPath"
} else {
  Write-Host 'To load a key, run: ssh-add.exe <path-to-private-key>'
}
Write-Host 'Restart WSL after this setup so it imports any updated Windows PATH.'
