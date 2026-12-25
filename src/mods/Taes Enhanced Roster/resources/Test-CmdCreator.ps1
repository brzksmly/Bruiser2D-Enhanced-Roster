# Synthetic console-creator regression test. No game, user saves or actual mod folder.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'FolderOwnership.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCmd.ps1') -FunctionsOnly
function Show-Note {param($Message)}
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Expect-Rejection([scriptblock]$Action,[string]$Message){
    $failed=$false;try{& $Action | Out-Null}catch{$failed=$true}
    Assert-Test $failed $Message
}
$root=Join-Path ([IO.Path]::GetTempPath()) ('BruiserCmdCreatorTest-'+[Guid]::NewGuid().ToString('N'))
$folder=Join-Path $root 'CustomBoxers'
$backups=Join-Path $root 'backups'
try{
    [void][IO.Directory]::CreateDirectory($folder)
    Assert-Test ((ConvertTo-CmdCreatorNumber '25' 0 25 0) -eq 25) 'Upper skill bound must be accepted.'
    Assert-Test ((ConvertTo-CmdCreatorNumber '0.045' -0.04 0.15 3) -eq 0.045) 'Height decimal input failed.'
    foreach($invalid in @('26','-1','NaN','Infinity','1.5','not a number')){
        Expect-Rejection {ConvertTo-CmdCreatorNumber $invalid 0 25 0} ('Invalid skill accepted: '+$invalid)
    }
    $template=Get-CreatorTemplate
    $row=Copy-CreatorRow $template
    $row.nameID='Synthetic CMD Boxer'
    $row.boxingIQ=12.25
    $row.skill[1]=25
    $row.wins=8;$row.fightsCount=8
    $result=Save-CreatorProfile $folder $backups $row $null (Get-FolderBaseNames)
    Assert-Test (Test-Path -LiteralPath $result.path -PathType Leaf) 'Profile was not saved.'
    $entry=@(Get-CreatorInventory $folder)[0]
    Assert-Test ($entry.row.boxingIQ -eq 12.25) 'Fractional game IQ did not survive round trip.'
    $copy=New-CmdCreatorDuplicate $entry.row
    Assert-Test ($copy.skill[1] -eq 25 -and $copy.boxingIQ -eq 12.25 -and $copy.wins -eq 0 -and $copy.fightsCount -eq 0) 'Duplicate must copy ratings and reset record.'
    $copy.skill[1]=16
    Assert-Test ($entry.row.skill[1] -eq 25) 'Duplicate mutated original.'
    $copy.nameID='Synthetic CMD Duplicate'
    [void](Save-CreatorProfile $folder $backups $copy $null (Get-FolderBaseNames))
    Expect-Rejection {Save-CreatorProfile $folder $backups $copy $null (Get-FolderBaseNames)} 'Duplicate name was not rejected.'
    $updated=Copy-CreatorRow $entry.row;$updated.skill[0]=21
    $edited=Save-CreatorProfile $folder $backups $updated $entry (Get-FolderBaseNames)
    Assert-Test (Test-Path -LiteralPath $edited.backup -PathType Leaf) 'Existing fighter edit did not create backup.'
    $seed=@(ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Tae_Real_Boxers_60.json'))))
    if($seed.Count -eq 1 -and $seed[0] -is [array]){$seed=@($seed[0])}
    Assert-Test ($seed.Count -eq 60) 'Unexpected default lineup count.'
    foreach($fighter in $seed){Assert-BoxerPreset $fighter $template}
    Write-Host 'PASS: CMD numbers, fractional IQ, named JSON, duplicate, edit and backup.' -ForegroundColor Green
}finally{
    if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
}
