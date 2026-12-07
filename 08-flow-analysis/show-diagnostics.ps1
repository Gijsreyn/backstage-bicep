<#
.SYNOPSIS
  Demo 8: count the errors and warnings Bicep reports for each scenario.

.DESCRIPTION
  Lints every file and lists the diagnostics per file.
  Run it with conditionalFlowAnalysis off and on in bicepconfig.json to see the difference.

.PARAMETER File
  The Bicep files to check. Default: the four scenarios.

.PARAMETER Bicep
  The Bicep CLI to use. Default: bicep-flow if that command exists, otherwise bicep.

.PARAMETER Detailed
  Also print every diagnostic with its position and message.
#>
[CmdletBinding()]
param(
  [string[]]$File = @("diagnostics.bicep", "private-endpoint.bicep", "encryption.bicep", "tiers.bicep"),
  [string]$Bicep,
  [switch]$Detailed
)

$ErrorActionPreference = "Stop"

if (!$Bicep) {
  $Bicep = if (Get-Command "bicep-flow" -ErrorAction SilentlyContinue) { "bicep-flow" } else { "bicep" }
}

$config = Get-Content (Join-Path $PSScriptRoot "bicepconfig.json") -Raw | ConvertFrom-Json
$flagOn = [bool]$config.experimentalFeaturesEnabled.conditionalFlowAnalysis
$flagSeen = $false

# A diagnostic looks like: C:\path\file.bicep(22,26) : Warning BCP321: Expected a value ... [https://aka.ms/...]
$pattern = '\((?<line>\d+),(?<column>\d+)\) : (?<level>Error|Warning) (?<code>[\w-]+): (?<message>.*?)( \[https?://\S+\])?$'

$rows = foreach ($path in $File) {
  # Exit code 1 means "has errors", which is a result here, not a failure of the script.
  $output = & $Bicep lint $path 2>&1 | ForEach-Object { "$_" }
  if ($output -match "experimental Bicep features have been enabled") { $flagSeen = $true }

  $found = foreach ($line in $output) {
    if ($line -match $pattern) { [pscustomobject]$Matches }
  }

  if ($Detailed) {
    foreach ($item in $found) {
      Write-Host ("{0}({1},{2}) {3} {4}: {5}" -f $path, $item.line, $item.column, $item.level, $item.code, $item.message)
    }
  }

  $codes = $found | Group-Object code | ForEach-Object {
    if ($_.Count -gt 1) { "$($_.Name) x$($_.Count)" } else { $_.Name }
  }

  [pscustomobject]@{
    File     = $path
    Errors   = @($found | Where-Object level -eq "Error").Count
    Warnings = @($found | Where-Object level -eq "Warning").Count
    Codes    = $codes -join ", "
  }
}

$version = (& $Bicep --version) -replace "^Bicep CLI version ", ""
Write-Host "Bicep $version, conditionalFlowAnalysis: $($flagOn ? 'on' : 'off')"
if ($flagOn -and !$flagSeen) {
  Write-Warning "The flag is on in bicepconfig.json, but this Bicep does not know it. Use the build of the PR."
}

$rows
