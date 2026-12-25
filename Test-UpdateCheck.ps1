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
$release.prerelease=$false
$release.assets=@($asset,$hash)
$current=Get-ModUpdateResult $release '0.6.1' $repo
Assert-UpdateTest ($current.message -like 'Up to Date*') 'Equal version must explicitly report Up to Date.'
$older=[pscustomobject]@{tag_name='v0.6.0';draft=$false;prerelease=$false;assets=@()}
Assert-UpdateTest ((Get-ModUpdateResult $older '0.6.1' $repo).status -eq 'Current') 'An unpublished local v0.6.1 must not downgrade.'
$view=Get-ModUpdateFooterView 'Current'
Assert-UpdateTest ($view.caption -ceq 'Up to Date' -and $view.button -ceq 'Check for Updates' -and $view.enabled) 'Current footer state failed.'
$view=Get-ModUpdateFooterView 'Checking'
Assert-UpdateTest (!$view.enabled -and $view.button -ceq 'Checking...') 'Checking must disable repeated clicks.'
$view=Get-ModUpdateFooterView 'Installing'
Assert-UpdateTest (!$view.enabled) 'Installing must disable repeated clicks.'
foreach($state in @('Available','Busy','GameRunning','WrongRoot','InstallFailed')){
    $view=Get-ModUpdateFooterView $state
    Assert-UpdateTest ($view.enabled -and $view.button -ceq 'Install Update') "Pending update not actionable: $state"
}
foreach($state in @('Incomplete','NotConfigured','Unavailable')){
    $view=Get-ModUpdateFooterView $state
    Assert-UpdateTest ($view.enabled -and $view.caption -cne 'Up to Date') "Inconclusive update check claimed success: $state"
}
Assert-UpdateTest ((Get-ModUpdateInstallIntent $false $false) -ceq 'Manual') 'Manual check must offer installation immediately.'
Assert-UpdateTest ((Get-ModUpdateInstallIntent $false $true) -ceq 'Manual') 'Manual check must not silently restart.'
Assert-UpdateTest ((Get-ModUpdateInstallIntent $true $false) -ceq 'Offer') 'Startup must respect auto-install opt-out.'
Assert-UpdateTest ((Get-ModUpdateInstallIntent $true $true) -ceq 'Automatic') 'Opted-in startup must install when safe.'
Write-Host 'PASS: offline update metadata, version, channel, asset, URL, configuration, footer and installation-intent checks.' -ForegroundColor Green
