# Synthetic local test. Does not access the installed game or actual CustomBoxers.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'FolderOwnership.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
function Show-Page {param($Title,$Color)}
function Show-Note {param($Message)}
function Read-Choice {param($Prompt,$Allowed,$Default);return $script:testAnswer}
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Expect-Rejection([scriptblock]$Action,[string]$Message){
    $failed=$false;try{& $Action | Out-Null}catch{$failed=$true}
    Assert-Test $failed $Message
}
$root=Join-Path ([IO.Path]::GetTempPath()) ('BruisersCreatorTest-'+[Guid]::NewGuid().ToString('N'))
$folder=Join-Path $root 'CustomBoxers';$backups=Join-Path $root 'backups'
[void](New-Item -ItemType Directory -Path $folder -Force)
try{
    $guide=Get-CreatorGuide
    Assert-Test (($guide.skills.name -join ',') -ceq 'Speed,Power,Agility,Stamina,Heart,Grit') 'Native skill order mismatch.'
    Assert-Test ($guide.choices.skinCol.Count -eq 6 -and $guide.choices.skinCol[0].rgb -ceq '#DDBCA2' -and $guide.choices.skinCol[5].rgb -ceq '#432323') 'Skin palette mismatch.'
    Assert-Test ($guide.choices.boxingStyle[1].label -ceq 'Slick' -and $guide.choices.boxingStyle[2].label -ceq 'Bully') 'Boxing style mapping mismatch.'
    Assert-Test ($guide.choices.hairStyle[0].label -ceq 'Bald' -and $guide.choices.hairStyle[5].label -ceq 'Spiked / messy hair') 'Hair labels mismatch.'
    Assert-Test ($guide.choices.flagStyle[0].label -ceq 'Wales' -and $guide.choices.flagStyle[18].label -ceq 'United States - vertical design' -and $guide.choices.flagStyle[23].label -ceq 'Puerto Rico') 'Flag mapping mismatch.'
    foreach($key in @('hairStyle','faceStyle','flagStyle','fat','skinCol','boxingStyle','patternStyle')){
        foreach($choice in $guide.choices.$key){
            Assert-Test (![string]::IsNullOrWhiteSpace([string]$choice.detail)) ('Missing selected-choice description: '+$key)
        }
    }
    $protected=@{'Protected Test'=$true}
    $row=Get-CreatorTemplate
    Assert-BoxerPreset $row $row
    Test-BoxerNumber ([double]12.25) 0 25 'Fractional IQ'
    foreach($bad in @('12',$true,([pscustomobject]@{value=12}),([double]::NaN),([double]::PositiveInfinity))){
        Expect-Rejection {Test-BoxerNumber $bad 0 25 'Invalid field'} 'Non-numeric or non-finite value accepted.'
    }
    Expect-Rejection {Test-BoxerNumber @(12,13) 0 25 'Array'} 'Numeric array accepted as scalar.'
    $row.nameID='Creator Test One'
    $row.skill=@(5,10,15,20,25,7.5)
    $first=Save-CreatorProfile $folder $backups $row $null $protected
    Assert-Test ([IO.Path]::GetFileName($first.path) -ceq 'Creator_Test_One.json') 'New filename was not name-only.'
    Assert-Test ((Get-CreatorFilenameStem 'Jax Briggs') -ceq 'Jax_Briggs') 'Space sanitization failed.'
    Expect-Rejection {Get-CreatorFilenameStem 'CON'} 'Reserved Windows name was accepted.'
    $collision=Copy-CreatorRow $row;$collision.nameID='Creator/Test One'
    $beforeCollision=Get-CreatorFileHash $first.path
    Expect-Rejection {Save-CreatorProfile $folder $backups $collision $null $protected} 'Sanitized filename collision was accepted.'
    Assert-Test ((Get-CreatorFileHash $first.path) -ceq $beforeCollision) 'Collision altered existing file.'
    Assert-Test (Test-Path -LiteralPath $first.path -PathType Leaf) 'New profile not written.'
    $inventory=@(Get-CreatorInventory $folder)
    Assert-Test ($inventory.Count -eq 1) 'Folder inventory count mismatch.'
    Assert-Test (Test-MatchesFolderProfile $row $inventory[0].row) 'New profile did not round-trip.'
    Expect-Rejection {Save-CreatorProfile $folder $backups $row $null $protected} 'Duplicate was accepted.'
    $invalid=Copy-CreatorRow $row;$invalid.nameID='Protected Test'
    Expect-Rejection {Save-CreatorProfile $folder $backups $invalid $null $protected} 'Protected name was accepted.'
    $invalid.nameID='Out of range';$invalid.skill[0]=26
    Expect-Rejection {Save-CreatorProfile $folder $backups $invalid $null $protected} 'Out-of-range skill was accepted.'
    $edited=Copy-CreatorRow $inventory[0].row;$edited.skill[1]=24;$edited.hairStyle=7
    $changed=Save-CreatorProfile $folder $backups $edited $inventory[0] $protected
    Assert-Test ($changed.path -ceq $first.path) 'Edit did not preserve original filename.'
    Assert-Test (Test-Path -LiteralPath $changed.backup -PathType Leaf) 'Edit backup missing.'
    $old=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($changed.backup))
    Assert-Test ($old.skill[1] -eq 10) 'Edit backup did not preserve previous stats.'
    Expect-Rejection {Save-CreatorProfile $folder $backups $row $inventory[0] $protected} 'Stale edit was accepted.'
    $second=Copy-CreatorRow $row;$second.nameID='Array Test Two'
    $third=Copy-CreatorRow $row;$third.nameID='Array Test Three'
    $arrayPath=Join-Path $folder 'array.json'
    [IO.File]::WriteAllText($arrayPath,(ConvertTo-Json -InputObject @($second,$third) -Depth 100))
    $inventory=@(Get-CreatorInventory $folder)
    $arrayEntry=@($inventory | Where-Object {$_.row.nameID -eq $second.nameID})[0]
    $editArray=Copy-CreatorRow $arrayEntry.row;$editArray.glovesCol=9
    [void](Save-CreatorProfile $folder $backups $editArray $arrayEntry $protected)
    $arrayCheck=@(ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($arrayPath)))
    if($arrayCheck.Count -eq 1 -and $arrayCheck[0] -is [array]){$arrayCheck=@($arrayCheck[0])}
    Assert-Test ($arrayCheck.Count -eq 2 -and $arrayCheck[0].glovesCol -eq 9) 'Array edit failed.'
    Assert-Test (Test-MatchesFolderProfile $third $arrayCheck[1]) 'Other array fighter changed.'
    # Simulate one loader-managed fighter, plus an untracked and a protected baseline slot.
    $saved=Copy-CreatorRow $row;$saved.wins=8;$saved.fightsCount=8
    $saved | Add-Member -NotePropertyName customID -NotePropertyValue '2026-12-24-1-0-0-123456'
    $untracked=Copy-CreatorRow $second
    $untracked | Add-Member -NotePropertyName customID -NotePropertyValue '2026-12-24-1-0-0-123457'
    $baseline=Copy-CreatorRow $third
    $baseline | Add-Member -NotePropertyName customID -NotePropertyValue '2026-12-24-1-0-0-123458'
    $baselines=@{};$baselines[$baseline.customID]=$true
    $ownership=[pscustomobject]@{entries=@([pscustomobject]@{id=$saved.customID;name=$saved.nameID},[pscustomobject]@{id=$baseline.customID;name=$baseline.nameID})}
    $base=[pscustomobject]@{rows=@($saved,$untracked,$baseline);value=(ConvertTo-Json -InputObject @($saved,$untracked,$baseline) -Compress -Depth 100)}
    $profiles=@(Get-BoxerFolderProfiles $folder)
    # Force candidate differences for both protected/untracked fixtures.
    $baselinePreset=@($profiles | Where-Object {$_.row.nameID -eq $baseline.nameID})[0]
    $baselinePreset.row.hairStyle=7
    $candidates=@(Get-ManagedBoxerTuneCandidates $base $profiles $ownership $protected $baselines)
    Assert-Test ($candidates.Count -eq 1 -and $candidates[0].id -ceq $saved.customID) 'Managed candidate protection failed.'
    $script:testAnswer='N'
    $decline=Update-ManagedBoxerTuning $base $profiles $ownership $protected $baselines
    Assert-Test ($decline.count -eq 0 -and $decline.base.value -ceq $base.value) 'Declined edit changed roster.'
    $script:testAnswer='Y'
    $applied=Update-ManagedBoxerTuning $base $profiles $ownership $protected $baselines
    Assert-Test ($applied.count -eq 1 -and $applied.base.rows.Count -eq 3) 'Managed update count mismatch.'
    $tuned=$applied.base.rows[0]
    Assert-Test ($tuned.skill[1] -eq 24 -and $tuned.hairStyle -eq 7) 'Managed fields not tuned.'
    Assert-Test ($tuned.customID -ceq $saved.customID -and $tuned.wins -eq 8 -and $tuned.fightsCount -eq 8) 'Managed ID/record changed.'
    Assert-Test ((ConvertTo-Json -InputObject $applied.base.rows[1] -Compress -Depth 100) -ceq (ConvertTo-Json -InputObject $untracked -Compress -Depth 100)) 'Untracked fighter changed.'
    Assert-Test ((ConvertTo-Json -InputObject $applied.base.rows[2] -Compress -Depth 100) -ceq (ConvertTo-Json -InputObject $baseline -Compress -Depth 100)) 'Baseline fighter changed.'
    Write-Host 'PASS: creation, boundaries, duplicate/protected names, backup, arrays, stale edit, and managed tuning.' -ForegroundColor Green
}finally{
    if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
}
