# Offline synthetic checks, no game, no GitHub connection.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'UpdateCore.ps1')
. (Join-Path $PSScriptRoot 'GuiProcess.ps1')
function Assert-UpdateTest([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
$repo='ExampleOwner/ExampleRepo'
$asset=[pscustomobject]@{name='Bruiser_Enhanced_Roster_v0.6.1.zip';state='uploaded';size=12345}
$hash=[pscustomobject]@{name='Bruiser_Enhanced_Roster_v0.6.1.zip.sha256';state='uploaded';size=101}
$release=[pscustomobject]@{tag_name='v0.6.1';draft=$false;prerelease=$false;assets=@($asset,$hash);html_url='https://example.invalid'}
$next=[pscustomobject]@{tag_name='v0.6.3';draft=$false;prerelease=$false;assets=@(
    [pscustomobject]@{name='Bruiser_Enhanced_Roster_v0.6.3.zip';state='uploaded';size=12345},
    [pscustomobject]@{name='Bruiser_Enhanced_Roster_v0.6.3.zip.sha256';state='uploaded';size=101}
)}
Assert-UpdateTest ((Get-ModUpdateResult $next '0.6.2' $repo).status -eq 'Available') 'Configured v0.6.2 must discover v0.6.3.'
Assert-UpdateTest ((Get-ModUpdateResult $next '0.6.3' $repo).status -eq 'Current') 'Installed v0.6.3 must report Current.'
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
# Exercise the same process handoff used by the dashboard, with no network.
$testRoot=Join-Path ([IO.Path]::GetTempPath()) ('ModUpdateTransportTest-'+[Guid]::NewGuid().ToString('N'))
$worker=$null
try{
    [void][IO.Directory]::CreateDirectory($testRoot)
    $config=Join-Path $testRoot 'update-config.json'
    $versionFile=Join-Path $testRoot 'version.txt'
    $resultPath=Join-Path $testRoot 'result.json'
    [IO.File]::WriteAllText($config,'{"repository":"","autoCheck":true}')
    [IO.File]::WriteAllText($versionFile,'0.6.1')
    Write-ModUpdateResultFile $resultPath $current
    $result=Read-ModUpdateResultFile $resultPath
    Assert-UpdateTest ($result.status -eq 'Current' -and $result.message -like 'Up to Date*') 'Structured current result lost.'
    Assert-UpdateTest (!(Test-Path -LiteralPath ($resultPath+'.tmp'))) 'Partial result was not cleaned.'
    Remove-Item -LiteralPath $resultPath -Force
    [IO.File]::WriteAllText($resultPath,'{"status":"Current"}')
    $threw=$false;try{[void](Read-ModUpdateResultFile $resultPath)}catch{$threw=$true}
    Assert-UpdateTest $threw 'Invalid response was accepted.'
    # The transport must succeed through the actual hidden process launcher,
    # without querying GitHub or requiring Process.ExitCode to be available.
    $worker=Start-ModUpdateCheckWorker (Join-Path $PSScriptRoot 'UpdateCheck.ps1') $config $versionFile
    $result=$null
    do{
        $result=Receive-ModUpdateCheckWorker $worker 40
        if($null -eq $result){Start-Sleep -Milliseconds 100}
    }while($null -eq $result)
    Assert-UpdateTest ($result.status -eq 'NotConfigured') 'Hidden worker result was not returned.'
    Stop-ModUpdateCheckWorker $worker
    Assert-UpdateTest (!(Test-Path -LiteralPath $worker.resultPath)) 'Temporary result was not removed.'
    $worker=$null
}finally{
    if($null -ne $worker){Stop-ModUpdateCheckWorker $worker}
    if(Test-Path -LiteralPath $testRoot){Remove-Item -LiteralPath $testRoot -Recurse -Force}
}
Write-Host 'PASS: offline version, metadata, footer, installation intent and hidden worker transport checks.' -ForegroundColor Green
