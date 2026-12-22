param(
  [switch]$SkipWindowsBuild
)

$ErrorActionPreference = 'Stop'
$results = [System.Collections.Generic.List[object]]::new()

function Add-VerificationResult {
  param([string]$Name, [string]$Status, [string]$Detail)
  $results.Add([pscustomobject]@{
    Step = $Name
    Status = $Status
    Detail = $Detail
  })
}

function Invoke-VerificationStep {
  param([string]$Name, [string]$Executable, [string[]]$Arguments)
  Write-Host "`n== $Name =="
  try {
    & $Executable @Arguments | Out-Host
    $code = $LASTEXITCODE
    if ($code -ne 0) {
      Add-VerificationResult $Name 'FAIL' "exit $code"
      return $false
    }
    Add-VerificationResult $Name 'PASS' 'exit 0'
    return $true
  } catch {
    Add-VerificationResult $Name 'FAIL' $_.Exception.Message
    return $false
  }
}

function Invoke-AlbinoVerification {
  $root = Split-Path -Parent $PSScriptRoot
  $sdkBin = Join-Path $root '.fvm/flutter_sdk/bin'
  $flutter = Join-Path $sdkBin 'flutter.bat'
  $dart = Join-Path $sdkBin 'dart.bat'
  if (!(Test-Path -LiteralPath $flutter)) {
    $flutter = Join-Path $sdkBin 'flutter'
    $dart = Join-Path $sdkBin 'dart'
  }
  if (!(Test-Path -LiteralPath $flutter)) {
    $command = Get-Command flutter -CommandType Application -ErrorAction SilentlyContinue |
      Select-Object -First 1
    if (!$command) {
      Add-VerificationResult 'SDK' 'FAIL' 'Flutter not found. Run fvm install or configure PATH.'
      return 1
    }
    $flutter = $command.Source
    $dart = Join-Path (Split-Path -Parent $flutter) 'dart.bat'
    if (!(Test-Path -LiteralPath $dart)) {
      $dart = Join-Path (Split-Path -Parent $flutter) 'dart'
    }
    Write-Host 'FVM SDK link unavailable; using Flutter from PATH.'
  }
  if (!(Test-Path -LiteralPath $dart)) {
    Add-VerificationResult 'SDK' 'FAIL' 'Dart executable missing from Flutter SDK.'
    return 1
  }

  try {
    $expectedFlutter = (Get-Content -Raw .fvmrc | ConvertFrom-Json).flutter
    $pubspec = Get-Content -Raw pubspec.yaml
    $dartMatch = [regex]::Match($pubspec, '(?m)^  sdk:\s*[''"]?([0-9]+\.[0-9]+\.[0-9]+)[''"]?\s*$')
    $flutterMatch = [regex]::Match($pubspec, '(?m)^  flutter:\s*[''"]?([0-9]+\.[0-9]+\.[0-9]+)[''"]?\s*$')
    if (!$dartMatch.Success -or !$flutterMatch.Success -or
        $flutterMatch.Groups[1].Value -ne $expectedFlutter) {
      throw 'SDK pins in .fvmrc and pubspec.yaml are missing or inconsistent.'
    }
    $versionOutput = & $flutter --version --machine
    if ($LASTEXITCODE -ne 0) { throw "flutter --version exited $LASTEXITCODE" }
    $version = ($versionOutput -join "`n") | ConvertFrom-Json
    $actualDart = [regex]::Match($version.dartSdkVersion, '^[0-9]+\.[0-9]+\.[0-9]+').Value
    $expectedDart = $dartMatch.Groups[1].Value
    if ($version.frameworkVersion -ne $expectedFlutter -or $actualDart -ne $expectedDart) {
      throw "Expected Flutter $expectedFlutter / Dart $expectedDart; got $($version.frameworkVersion) / $actualDart."
    }
    Add-VerificationResult 'SDK' 'PASS' "Flutter $expectedFlutter / Dart $actualDart"
  } catch {
    Add-VerificationResult 'SDK' 'FAIL' $_.Exception.Message
    return 1
  }

  $null = Invoke-VerificationStep 'Format' $dart @('format', '--output=none', '--set-exit-if-changed', 'lib', 'test')
  $dependenciesReady = Invoke-VerificationStep 'Pub get' $flutter @('pub', 'get', '--enforce-lockfile')
  if ($dependenciesReady) {
    $null = Invoke-VerificationStep 'Analyze' $flutter @('analyze', '--no-pub')
    $null = Invoke-VerificationStep 'Test' $flutter @('test', '--no-pub')
  } else {
    Add-VerificationResult 'Analyze' 'UNVERIFIED' 'Dependency resolution failed.'
    Add-VerificationResult 'Test' 'UNVERIFIED' 'Dependency resolution failed.'
  }

  if ($SkipWindowsBuild) {
    Add-VerificationResult 'Windows Release build' 'UNVERIFIED' 'Skipped by request.'
  } elseif ($env:OS -ne 'Windows_NT') {
    Add-VerificationResult 'Windows Release build' 'UNVERIFIED' 'Windows is required.'
  } elseif (!$dependenciesReady) {
    Add-VerificationResult 'Windows Release build' 'UNVERIFIED' 'Dependency resolution failed.'
  } else {
    $null = Invoke-VerificationStep 'Windows Release build' $flutter @('build', 'windows', '--release', '--no-pub')
  }

  if ($results.Status -contains 'FAIL') { return 1 }
  if ($results.Status -contains 'UNVERIFIED') { return 2 }
  return 0
}

Push-Location (Split-Path -Parent $PSScriptRoot)
try {
  $exitCode = Invoke-AlbinoVerification
} finally {
  Pop-Location
  Write-Host "`nVerification summary"
  $results | Format-Table -AutoSize | Out-Host
}
exit $exitCode
