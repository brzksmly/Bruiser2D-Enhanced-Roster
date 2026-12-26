# Synthetic paired directory, malicious ZIP and rollback tests. No game/Internet required.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'UpdateCore.ps1')
. (Join-Path $PSScriptRoot 'MigrationCore.ps1')
. (Join-Path $PSScriptRoot 'UpdateInstallCore.ps1')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Put-Test([string]$Path,[string]$Data){
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    [IO.File]::WriteAllText($Path,$Data)
}
function New-TestMod([string]$Base){
    $mod=Join-Path $Base 'mods\Taes Enhanced Roster'
    Put-Test (Join-Path $mod 'resources\mod-version.txt') '0.6.0'
    return $mod
}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('TaeMigrationTest-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
try{
    # Migration: distinct files, differing custom profile, legacy state and whole old tree.
    $game=Join-Path $fixture 'Migration'
    $mod=New-TestMod $game
    $old=Join-Path $game 'mods\TaeRosterMod'
    Put-Test (Join-Path $game 'data.win') 'game sentinel'
    Put-Test (Join-Path $old 'CustomBoxers\Kimbo.json') 'old Kimbo'
    Put-Test (Join-Path $old 'CustomBoxers\Jake.json') 'old Jake'
    Put-Test (Join-Path $mod 'CustomBoxers\Kimbo.json') 'active Kimbo'
    Put-Test (Join-Path $old 'backups\career\receipt.json') 'career receipt'
    Put-Test (Join-Path $old 'install-state.json') 'original state'
    Put-Test (Join-Path $old 'logs\old.log') 'old log'
    Put-Test (Join-Path $old 'resources\Old.ps1') 'old launcher'
    $result=Invoke-ModLegacyMigration $game {}
    Assert-Test (!(Test-Path -LiteralPath $old)) 'Legacy directory still active after migration.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'CustomBoxers\Jake.json'))) -ceq 'old Jake') 'Missing legacy boxer.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'CustomBoxers\Kimbo.json'))) -ceq 'active Kimbo') 'Conflicting active boxer overwritten.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $result.archive 'CustomBoxers\Kimbo.json'))) -ceq 'old Kimbo') 'Conflicting older boxer lost.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'backups\career\receipt.json'))) -ceq 'career receipt') 'Backup receipt not migrated.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'backups\install-state.json'))) -ceq 'original state') 'Legacy installed state not normalized.'
    Assert-Test (Test-Path -LiteralPath (Join-Path $result.archive 'resources\Old.ps1')) 'Complete old folder not retained.'
    Assert-Test (!(Test-Path -LiteralPath (Join-Path $mod 'resources\Old.ps1'))) 'Old resource incorrectly reactivated.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $game 'data.win'))) -ceq 'game sentinel') 'Game data changed.'
    Assert-Test ($null -eq (Invoke-ModLegacyMigration $game {})) 'Repeated migration was not a no-op.'

    # Critical conflict refuses before writing, with both originals intact.
    $game=Join-Path $fixture 'Conflict'
    $mod=New-TestMod $game
    $old=Join-Path $game 'mods\TaeRosterMod'
    Put-Test (Join-Path $old 'backups\receipt.json') 'old receipt'
    Put-Test (Join-Path $mod 'backups\receipt.json') 'new receipt'
    Put-Test (Join-Path $old 'CustomBoxers\Other.json') 'old boxer'
    $threw=$false;try{[void](Invoke-ModLegacyMigration $game {})}catch{$threw=$true}
    Assert-Test $threw 'Conflicting receipt did not stop migration.'
    Assert-Test (!(Test-Path -LiteralPath (Join-Path $mod 'CustomBoxers\Other.json'))) 'Conflict preflight wrote data.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $old 'backups\receipt.json'))) -ceq 'old receipt') 'Older receipt lost.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'backups\receipt.json'))) -ceq 'new receipt') 'Active receipt changed.'

    # Interrupted copy is retry-safe: the old folder remains until all copies are verified.
    $game=Join-Path $fixture 'Retry'
    $mod=New-TestMod $game
    $old=Join-Path $game 'mods\TaeRosterMod'
    Put-Test (Join-Path $old 'CustomBoxers\A.json') 'one'
    Put-Test (Join-Path $old 'CustomBoxers\B.json') 'two'
    $script:migrationChecks=0
    $threw=$false
    try{[void](Invoke-ModLegacyMigration $game {$script:migrationChecks++;if($script:migrationChecks -eq 3){throw 'Simulated interruption'}})}catch{$threw=$true}
    Assert-Test ($threw -and (Test-Path -LiteralPath $old)) 'Interrupted migration lost legacy directory.'
    Assert-Test (Test-Path -LiteralPath (Join-Path $mod 'CustomBoxers\A.json')) 'Expected first verified copy before interruption.'
    $result=Invoke-ModLegacyMigration $game {}
    Assert-Test (Test-Path -LiteralPath (Join-Path $mod 'CustomBoxers\B.json')) 'Migration retry failed.'
    Assert-Test (Test-Path -LiteralPath (Join-Path $result.archive 'CustomBoxers\A.json')) 'Legacy archive missing on retry.'

    # Updater zip path and checksum validation.
    Assert-Test (Test-ModReleaseRelativePath 'resources/GuiLauncher.ps1') 'Valid release path refused.'
    foreach($bad in @('../data.win','backups/receipt.json','CustomBoxers/Kimbo.json','starter-boxers-v1.flag','resources/../x.ps1','resources/CON.txt','resources/a.ps1:stream','resources/a.ps1.','resources/Examples/../../data.win','resources\GuiLauncher.ps1')){
        Assert-Test (!(Test-ModReleaseRelativePath $bad)) "Unsafe update path accepted: $bad"
    }
    $sha=Join-Path $fixture 'asset.sha256'
    $digest='a'*64
    Put-Test $sha ($digest+'  Bruiser_Enhanced_Roster_v0.6.2.zip')
    Assert-Test ((Get-ModReleaseSha256 $sha 'Bruiser_Enhanced_Roster_v0.6.2.zip') -ceq $digest.ToUpperInvariant()) 'Checksum parsing failed.'
    $threw=$false;try{[void](Get-ModReleaseSha256 $sha 'wrong.zip')}catch{$threw=$true}
    Assert-Test $threw 'Checksum for a different filename accepted.'

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Add-Type -AssemblyName System.IO.Compression
    $badZip=Join-Path $fixture 'bad.zip'
    $zip=[IO.Compression.ZipFile]::Open($badZip,[IO.Compression.ZipArchiveMode]::Create)
    try{$entry=$zip.CreateEntry('mods/Taes Enhanced Roster/resources/../escape.ps1');$stream=$entry.Open();$stream.Dispose()}finally{$zip.Dispose()}
    $threw=$false;try{[void](Expand-ModVerifiedRelease $badZip (Join-Path $fixture 'bad-stage') '0.6.1' 'ExampleOwner/ExampleRepo')}catch{$threw=$true}
    Assert-Test $threw 'Unsafe ZIP entry was accepted.'
    Assert-Test (!(Test-Path -LiteralPath (Join-Path $fixture 'bad-stage\escape.ps1'))) 'ZIP wrote an escaping file.'

    # Create a complete valid synthetic release from the current source resources.
    $goodZip=Join-Path $fixture 'good.zip'
    $zip=[IO.Compression.ZipFile]::Open($goodZip,[IO.Compression.ZipArchiveMode]::Create)
    $prefix='mods/Taes Enhanced Roster/'
    $sourceRoot=Split-Path -Parent $PSScriptRoot
    $version=([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'mod-version.txt'))).Trim()
    try{
        foreach($relative in @('Enhanced Roster.bat','README.txt','CustomBoxers/How to add boxers.txt')){
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,(Join-Path $sourceRoot ($relative.Replace('/','\'))),($prefix+$relative))
        }
        foreach($item in @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Examples') -Filter '*.json' -File)){
            $relative='resources/Examples/'+$item.Name
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$item.FullName,($prefix+$relative))
        }
        foreach($item in @(Get-ChildItem -LiteralPath $PSScriptRoot -File | Where-Object {Test-ModReleaseRelativePath ('resources/'+$_.Name)})){
            $relative='resources/'+$item.Name
            if($item.Name -eq 'update-config.json'){
                $entry=$zip.CreateEntry($prefix+$relative)
                $writer=[IO.StreamWriter]::new($entry.Open())
                try{$writer.Write('{"repository":"ExampleOwner/ExampleRepo","autoCheck":true}')}finally{$writer.Dispose()}
            }else{[void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$item.FullName,($prefix+$relative))}
        }
    }finally{$zip.Dispose()}
    $expanded=@(Expand-ModVerifiedRelease $goodZip (Join-Path $fixture 'good-stage') $version 'ExampleOwner/ExampleRepo')
    Assert-Test ($expanded.Count -gt 40) 'Complete known release failed expansion.'
    $threw=$false;try{[void](Expand-ModVerifiedRelease $goodZip (Join-Path $fixture 'wrong-repo') $version 'OtherOwner/OtherRepo')}catch{$threw=$true}
    Assert-Test $threw 'Package with wrong repository accepted.'

    # Update transaction and simulated mid-write rollback, with private files untouched.
    $game=Join-Path $fixture 'Update'
    $mod=New-TestMod $game
    Put-Test (Join-Path $mod 'README.txt') 'old guide'
    Put-Test (Join-Path $mod 'CustomBoxers\Keep.json') 'private fighter'
    Put-Test (Join-Path $mod 'backups\receipt.json') 'private backup'
    Put-Test (Join-Path $mod 'resources\Private.json') 'unlisted resource'
    Put-Test (Join-Path $mod 'starter-boxers-v1.flag') '1'
    Put-Test (Join-Path $game 'data.win') 'game data'
    $stage=Join-Path $fixture 'transaction-stage'
    Put-Test (Join-Path $stage 'README.txt') 'new guide'
    Put-Test (Join-Path $stage 'resources\New.ps1') 'Write-Host test'
    Put-Test (Join-Path $stage 'resources\mod-version.txt') '0.6.1'
    $records=@()
    foreach($rel in @('README.txt','resources/New.ps1','resources/mod-version.txt')){
        $path=Join-Path $stage ($rel.Replace('/','\'))
        $records+=[pscustomobject]@{relative=$rel;path=$path;hash=(Get-ModFileSHA256 $path)}
    }
    $script:installChecks=0
    $recovery=New-ModRecoveryDirectory $game 'update'
    $threw=$false
    try{Install-ModStagedRelease $mod $recovery $records {$script:installChecks++;if($script:installChecks -eq 3){throw 'Simulated write interruption'}}}catch{$threw=$true}
    Assert-Test $threw 'Simulated update failure did not stop.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'README.txt'))) -ceq 'old guide') 'Rollback did not restore previous guide.'
    Assert-Test (!(Test-Path -LiteralPath (Join-Path $mod 'resources\New.ps1'))) 'Rollback left new release file active.'
    Assert-Test (!(Test-Path -LiteralPath (Join-Path $mod 'update-transaction.json'))) 'Completed rollback left a transaction marker.'
    $recovery=New-ModRecoveryDirectory $game 'update'
    Install-ModStagedRelease $mod $recovery $records {}
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'resources\mod-version.txt'))) -ceq '0.6.1') 'Version marker not installed.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $mod 'README.txt'))) -ceq 'new guide') 'New release file missing.'
    Assert-Test (([IO.File]::ReadAllText((Join-Path $recovery 'previous-files\README.txt'))) -ceq 'old guide') 'Rollback backup not preserved.'
    foreach($pair in @(@('CustomBoxers\Keep.json','private fighter'),@('backups\receipt.json','private backup'),@('resources\Private.json','unlisted resource'),@('starter-boxers-v1.flag','1'))){
        Assert-Test (([IO.File]::ReadAllText((Join-Path $mod $pair[0]))) -ceq $pair[1]) "Private file changed: $($pair[0])"
    }
    Assert-Test (([IO.File]::ReadAllText((Join-Path $game 'data.win'))) -ceq 'game data') 'Updater changed game data.'
    Write-Host 'PASS: migration, conflict protection, interrupted-copy retry, ZIP validation, rollback, and user data preservation.' -ForegroundColor Green
}finally{
    if(Test-Path -LiteralPath $fixture){Remove-Item -LiteralPath $fixture -Recurse -Force}
}
