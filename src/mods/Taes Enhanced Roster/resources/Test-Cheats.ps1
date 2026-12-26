# Synthetic save test; never touches the actual game or save directory.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Assert-ModCheatClosed([string]$Root){}
$root=Join-Path ([IO.Path]::GetTempPath()) ('TaeCheatTest-'+[Guid]::NewGuid().ToString('N'))
$oldEnv=$env:LOCALAPPDATA
$expectedDir=Join-Path $root 'mods\Taes Enhanced Roster\backups\cheats'
Assert-Test ((Get-ModCheatBackupDir $root) -ceq $expectedDir) 'Wrong shared cheat backup directory.'
Assert-Test ((Get-ModCheatReceiptPath $expectedDir 'slot_0.json' 'cash') -ceq (Join-Path $expectedDir 'slot_0.json.cash.receipt.json')) 'Receipt path mismatch.'
try{
    $env:LOCALAPPDATA=$root
    $saves=Join-Path $root 'new_boxing_game_0_1\savedata'
    [void][IO.Directory]::CreateDirectory($saves)
    $file=Join-Path $saves 'slot_0.json'
    $raw='{"careerID":"synthetic","fighterPlayer":{"skill":[5,5]},"cash":42.0,"skillPoints":2.0,"other":99}'
    [IO.File]::WriteAllText($file,$raw)
    [void](Invoke-ModCareerCheat $root 'slot_0.json' 'cash' $true)
    Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw.Replace('42.0','100000000')) 'Only the cash token should change.'
    [void](Invoke-ModCareerCheat $root 'slot_0.json' 'cash' $false)
    Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw) 'Exact cash restoration failed.'
    [void](Invoke-ModCareerCheat $root 'slot_0.json' 'skillPoints' $true)
    Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw.Replace('skillPoints":2.0','skillPoints":100')) 'Skill points edit failed.'
    [IO.File]::WriteAllText($file,$raw.Replace('skillPoints":2.0','skillPoints":99'))
    $rejected=$false
    try{[void](Invoke-ModCareerCheat $root 'slot_0.json' 'skillPoints' $false)}catch{$rejected=$true}
    Assert-Test $rejected 'Changed progress must not be overwritten.'
    [void](Clear-ModCareerCheatReceipt $root 'slot_0.json' 'skillPoints')
    Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw.Replace('skillPoints":2.0','skillPoints":99')) 'Keep Current Progress must not change the save.'
    Write-Host 'Synthetic cheat save checks passed.'
}finally{
    $env:LOCALAPPDATA=$oldEnv
    if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
}
