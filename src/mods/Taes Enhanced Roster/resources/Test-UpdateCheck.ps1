# Offline synthetic checks, no game, no GitHub connection.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'UpdateCore.ps1')
function Assert-UpdateTest([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
$repo='ExampleOwner/ExampleRepo'
$asset=[pscustomobject]@{name='Bruiser_Enhanced_Roster_v0.6.1.zip';state='uploaded';size=12345}
$hash=[pscustomobject]@{name='Bruiser_Enhanced_Roster_v0.6.1.zip.sha256';state='uploaded';size=101}
$release=[pscustomobject]@{tag_name='v0.6.1';draft=$false;prerelease=$false;assets=@($asset,$hash);html_url='https://example.invalid'}
$r=Get-ModUpdateResult $release '0.6.0' $repo
Assert-UpdateTest ($r.status -eq 'Available' -and $r.releaseUrl -ceq 'https://github.com/ExampleOwner/ExampleRepo/releases/tag/v0.6.1') 'New stable release or constructed URL failed.'
Assert-UpdateTest ((Get-ModUpdateResult $release '0.6.1' $repo).status -eq 'Current') 'Equal version failed.'
Assert-UpdateTest ((Get-ModUpdateResult $release '0.7.0' $repo).status -eq 'Current') 'Downgrade prevention failed.'
Assert-UpdateTest ((ConvertTo-ModUpdateVersion '0.10.0') -gt (ConvertTo-ModUpdateVersion '0.9.9')) 'Numeric version comparison failed.'
$release.assets=@($asset)
Assert-UpdateTest ((Get-ModUpdateResult $release '0.6.0' $repo).status -eq 'Incomplete') 'Missing checksum was not flagged.'
$release.assets=@($asset,$hash,$asset)
Assert-UpdateTest ((Get-ModUpdateResult $release '0.6.0' $repo).status -eq 'Incomplete') 'Duplicate asset was not flagged.'
$release.prerelease=$true
$threw=$false;try{[void](Get-ModUpdateResult $release '0.6.0' $repo)}catch{$threw=$true}
Assert-UpdateTest $threw 'Prerelease was not rejected.'
foreach($unsafe in @('https://github.com/owner/repo','owner/../other','owner/repo?x=1','owner/..','owner/repo/','owner/repo#x')){
    Assert-UpdateTest (!(Test-ModUpdateRepository $unsafe)) "Unsafe repo accepted: $unsafe"
}
Assert-UpdateTest (Test-ModUpdateRepository $repo) 'Valid repository was rejected.'
$testRoot=Join-Path ([IO.Path]::GetTempPath()) ('ModUpdateTest-'+[Guid]::NewGuid().ToString('N'))
try{
    [void](New-Item -ItemType Directory -Path $testRoot)
    $config=Join-Path $testRoot 'update-config.json'
    [IO.File]::WriteAllText($config,'{"repository":"","autoCheck":true}')
    $r=& (Join-Path $PSScriptRoot 'UpdateCheck.ps1') -ConfigPath $config | ConvertFrom-Json
    Assert-UpdateTest ($r.status -eq 'NotConfigured') 'Unconfigured builds must never query GitHub.'
    [IO.File]::WriteAllText($config,'{"repository":"owner/../bad","autoCheck":true}')
    $r=& (Join-Path $PSScriptRoot 'UpdateCheck.ps1') -ConfigPath $config | ConvertFrom-Json
    Assert-UpdateTest ($r.status -eq 'Unavailable') 'Invalid configuration did not fail safely.'
}finally{if(Test-Path -LiteralPath $testRoot){Remove-Item -LiteralPath $testRoot -Recurse -Force}}
Write-Host 'PASS: offline update metadata, version, channel, asset, URL and configuration checks.' -ForegroundColor Green
