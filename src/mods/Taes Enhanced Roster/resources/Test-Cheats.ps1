# Synthetic game-file edit test: a small stand-in file, never the actual game.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Write-ModLog([string]$Message,[string]$Level){}
function Write-ModWarning([string]$Message){$script:warned++}
function Get-BruisersGameExecutables([string]$Root){'x.exe'}
function Get-BruisersProcesses([string]$Root){if($script:running){'game'}}
function Expect-Stop([scriptblock]$Do,[string]$Message){$stopped=$false;try{& $Do}catch{$stopped=$true};Assert-Test $stopped $Message}
# The real table: same length on both sides, no overlap, and inside both file sizes
$seen=@{}
foreach($group in @('ageMine','ageOthers','stamina')){
    foreach($edit in $script:ModGameEdits[$group]){
        Assert-Test ($edit.original.Length -eq $edit.enabled.Length -and $edit.original -cne $edit.enabled) 'Edit lengths do not match.'
        foreach($at in @(@('o',$edit.offset,$script:ModGameSize),@('p',$edit.pack,$script:ModPackGameSize))){
            for($i=0;$i -lt $edit.original.Length/2;$i++){$key=$at[0]+($at[1]+$i);Assert-Test (!$seen.ContainsKey($key) -and ($at[1]+$i) -lt $at[2]) 'Edits overlap or leave the file.';$seen[$key]=$true}
        }
    }
}
$known=Get-ModKnownBuild
Assert-Test ($known.size -eq $script:ModGameSize -and $known.holidaySize -eq $script:ModPackGameSize -and @($known.holidayPreviousSHA256).Count -eq 3 -and @($known.holidayPreviousSHA256 | Where-Object {$_ -notmatch '^[A-F0-9]{64}$'}).Count -eq 0 -and $known.holidayPreviousSHA256 -notcontains $known.holidayPatchedSHA256) 'Known build data is incomplete.'
$root=Join-Path ([IO.Path]::GetTempPath()) ('TaeCheatTest-'+[Guid]::NewGuid().ToString('N'))
try{
    [void][IO.Directory]::CreateDirectory($root);$live=Join-Path $root 'data.win';$script:running=$false;$script:warned=0
    # Shrink the layout: each edit gets its own place in a small file. The read block is 4 MB, so use 5 MB and
    # put one edit across the block edge.
    $script:ModGameSize=5000000;$script:ModPackGameSize=5000928;$script:ModOldPacks=@(@{size=5000668;shift=264},@{size=5000920;shift=4});$at=1000
    foreach($group in @('ageMine','ageOthers','stamina')){foreach($edit in $script:ModGameEdits[$group]){$edit.offset=$at;$edit.pack=$at+928;$at+=40}}
    $script:ModGameEdits.ageMine[1].offset=4194302;$script:ModGameEdits.ageMine[1].pack=4194561
    function New-Game([long]$Size){
        $bytes=New-Object byte[] $Size;(New-Object Random 3).NextBytes($bytes)
        foreach($group in $script:ModGameEdits.Keys){foreach($edit in $script:ModGameEdits[$group]){$x=Convert-ModCheatHex $edit.original;$p=Get-ModEditPosition $edit $Size;[Array]::Copy($x,0,$bytes,$p,$x.Length)}}
        [IO.File]::WriteAllBytes($live,$bytes);return (Get-ModCheatFileHash $live)
    }
    $clean=New-Game 5000000
    $script:fake=[pscustomobject]@{originalSHA256='x';patchedSHA256=$clean;holidayPatchedSHA256='y';holidayPreviousSHA256='z'}
    function Get-ModKnownBuild {return $script:fake}
    Assert-Test ((Get-ModBaseGameHash $live) -ceq $clean) 'Plain file hash is wrong.'
    foreach($group in @('ageMine','ageOthers')){
        Assert-Test ((Get-ModGameEditState $live $group) -eq 'Off' -and (Set-ModGameEdit $root $group $true) -and (Get-ModGameEditState $live $group) -eq 'On') "$group was not turned on."
        Assert-Test (!(Set-ModGameEdit $root $group $true)) 'Turning it on twice changed the file.'
    }
    Assert-Test ((Get-ModCheatFileHash $live) -cne $clean -and (Get-ModBaseGameHash $live) -ceq $clean) 'A paused age hides the known game version.'
    Assert-Test ((@(Get-ModPausedAges $root) -join ',') -ceq 'ageMine,ageOthers') 'Paused ages were not found.'
    $paused=@(Get-ModPausedAges $root);Clear-ModPausedAges $root
    Assert-Test ((Get-ModCheatFileHash $live) -ceq $clean) 'Unpausing did not restore the exact file.'
    Restore-ModPausedAges $root $paused
    Assert-Test (@(Get-ModPausedAges $root).Count -eq 2 -and $script:warned -eq 0) 'Ages were not paused again.'
    Clear-ModPausedAges $root
    # Interrupted change, game running, changed game file, other version
    $fs=[IO.File]::OpenWrite($live);$fs.Position=$script:ModGameEdits.ageMine[0].offset;$x=Convert-ModCheatHex $script:ModGameEdits.ageMine[0].enabled;$fs.Write($x,0,4);$fs.Dispose()
    Assert-Test ((Get-ModGameEditState $live 'ageMine') -eq 'Mixed' -and (Get-ModBaseGameHash $live) -ceq $clean) 'An interrupted change was not recognized.'
    Assert-Test ((Set-ModGameEdit $root 'ageMine' $false) -and (Get-ModCheatFileHash $live) -ceq $clean) 'An interrupted change was not repaired.'
    $script:running=$true;Expect-Stop {Set-ModGameEdit $root 'ageMine' $true} 'Changed the file while the game was running.';$script:running=$false
    $script:fake.patchedSHA256='other';Expect-Stop {Set-ModGameEdit $root 'ageMine' $true} 'Changed an unknown game file.'
    Assert-Test ((Get-ModCheatFileHash $live) -ceq $clean) 'A refused change still wrote to the file.'
    $script:fake.patchedSHA256=$clean
    [IO.File]::WriteAllBytes((Join-Path $root 'short.win'),(New-Object byte[] 900));Assert-Test ((Get-ModGameEditState (Join-Path $root 'short.win') 'ageMine') -eq 'Unsupported' -and (Get-ModGameEditState (Join-Path $root 'none.win') 'ageMine') -eq 'Unavailable') 'Unsupported files were not recognized.'
    # Free Punches is turned off, with ages left alone
    [void](Set-ModGameEdit $root 'ageOthers' $true);[void](Set-ModGameEdit $root 'stamina' $true)
    Repair-ModGameEdits $root
    Assert-Test ((Get-ModGameEditState $live 'stamina') -eq 'Off' -and (Get-ModGameEditState $live 'ageOthers') -eq 'On') 'Free Punches was not turned off.'
    # The Holiday Pack, now and before v0.7.1: ages work in both, and turning them off gives back the exact file
    foreach($size in @(5000928,5000668,5000920)){
        $pack=New-Game $size;$script:fake.holidayPatchedSHA256='y';$script:fake.holidayPreviousSHA256=@('z',$pack)
        if($size -eq 5000928){$script:fake.holidayPatchedSHA256=$pack;$script:fake.holidayPreviousSHA256=@('z','w')}
        Assert-Test ((Set-ModGameEdit $root 'ageMine' $true) -and (Set-ModGameEdit $root 'stamina' $true) -and (Get-ModBaseGameHash $live) -ceq $pack) "Edits failed in the pack file of $size bytes."
        Repair-ModGameEdits $root;Clear-ModPausedAges $root
        Assert-Test ((Get-ModCheatFileHash $live) -ceq $pack) "The pack file of $size bytes was not restored exactly."
    }
    Write-Host 'PASS: age pause on, off, repaired and refused; exact restore; Free Punches retired; new and older pack.' -ForegroundColor Green
}finally{if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}}
