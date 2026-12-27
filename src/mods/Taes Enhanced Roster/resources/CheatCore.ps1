# Exact game-file edits used by the Cheats tab, and the shared rules for career saves.
# Every edit keeps the file the same size. "offset" is for the clean and Enhanced Roster files,
# "pack" is for the Holiday Pack version. In older packs the same places are a few bytes earlier.
$script:ModGameSize=524918986
$script:ModPackGameSize=525029322
# Older pack files: size, and how many bytes earlier. v0.6.9 to v0.7.0, then v0.7.1.
$script:ModOldPacks=@(@{size=525008202;shift=264},@{size=525023946;shift=4})
$script:ModGameEdits=@{
    # Birthdays of the player, and the yearly health and skill loss that comes with age.
    ageMine=@(
        @{offset=0x616F74;pack=0x61878C;original='01000F84';enabled='00000F84'},
        @{offset=0x616FA4;pack=0x6187BC;original='20000F84';enabled='FF7F0F84'},
        @{offset=0x616FAC;pack=0x6187C4;original='0D0000B8';enabled='190000B8'},
        @{offset=0x2804D4;pack=0x2806E0;original='1A000F84';enabled='FF7F0F84'}
    )
    # Birthdays on the professional and bare-knuckle ladders.
    ageOthers=@(
        @{offset=0x616CEC;pack=0x618504;original='01000F84';enabled='00000F84'},
        @{offset=0x616DC8;pack=0x6185E0;original='01000F84';enabled='00000F84'}
    )
    # Free Punches was removed in v0.7.0. Kept only so the launcher can turn it off.
    stamina=@(
        @{offset=0x37A198;pack=0x37A53C;original='000000000000E03F';enabled='0000000000000000'},
        @{offset=0x37A1C4;pack=0x37A568;original='9A9999999999E93F';enabled='0000000000000000'},
        @{offset=0x37A1F0;pack=0x37A594;original='01000F84';enabled='00000F84'}
    )
}
function Convert-ModCheatHex([string]$Hex){
    $bytes=New-Object byte[] ($Hex.Length/2)
    for($i=0;$i -lt $bytes.Length;$i++){$bytes[$i]=[Convert]::ToByte($Hex.Substring($i*2,2),16)}
    return ,$bytes
}
function Get-ModCheatFileHash([string]$Path){return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()}
function Get-ModEditPosition($Edit,[long]$Length){
    if($Length -eq $script:ModPackGameSize){return [long]$Edit.pack}
    foreach($old in $script:ModOldPacks){if($Length -eq $old.size){return ([long]$Edit.pack-$old.shift)}}
    if($Length -eq $script:ModGameSize){return [long]$Edit.offset}
    return [long]-1
}
function Read-ModEditHex($Stream,[long]$Position,[int]$Count){
    $buf=New-Object byte[] $Count
    $Stream.Position=$Position
    if($Stream.Read($buf,0,$Count) -ne $Count){return ''}
    return [BitConverter]::ToString($buf).Replace('-','')
}
function Get-ModStreamEditState($Stream,[string]$Group){
    $original=0;$enabled=0;$edits=@($script:ModGameEdits[$Group])
    foreach($edit in $edits){
        $at=Get-ModEditPosition $edit $Stream.Length
        if($at -lt 0){return 'Unsupported'}
        $hex=Read-ModEditHex $Stream $at ($edit.original.Length/2)
        if($hex -ceq $edit.original){$original++}elseif($hex -ceq $edit.enabled){$enabled++}else{return 'Unsupported'}
    }
    if($original -eq $edits.Count){return 'Off'}
    if($enabled -eq $edits.Count){return 'On'}
    return 'Mixed'
}
function Get-ModGameEditState([string]$Path,[string]$Group){
    if(!(Test-Path -LiteralPath $Path -PathType Leaf)){return 'Unavailable'}
    $stream=$null
    try{
        $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        return (Get-ModStreamEditState $stream $Group)
    }catch{return 'Unavailable'}finally{if($stream){$stream.Dispose()}}
}
# SHA-256 of data.win as if every cheat edit were off, so a paused age never looks like an unknown game.
function Get-ModBaseGameHash([string]$Path){
    $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    $sha=[Security.Cryptography.SHA256]::Create()
    try{
        $undo=@()
        foreach($group in $script:ModGameEdits.Keys){
            if((Get-ModStreamEditState $stream $group) -notin @('On','Mixed')){continue}
            foreach($edit in @($script:ModGameEdits[$group])){$undo+=[pscustomobject]@{at=(Get-ModEditPosition $edit $stream.Length);bytes=(Convert-ModCheatHex $edit.original)}}
        }
        $stream.Position=0
        $size=4194304;$buf=New-Object byte[] $size;[long]$start=0
        while(($read=$stream.Read($buf,0,$size)) -gt 0){
            foreach($item in $undo){
                for($i=0;$i -lt $item.bytes.Length;$i++){
                    $at=$item.at+$i-$start
                    if($at -ge 0 -and $at -lt $read){$buf[$at]=$item.bytes[$i]}
                }
            }
            [void]$sha.TransformBlock($buf,0,$read,$buf,0)
            $start+=$read
        }
        [void]$sha.TransformFinalBlock($buf,0,0)
        return [BitConverter]::ToString($sha.Hash).Replace('-','')
    }finally{$sha.Dispose();$stream.Dispose()}
}
function Get-ModKnownBuild {return (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json'))))}
function Assert-ModCheatClosed([string]$Root){
    if(!(Test-Path -LiteralPath (Join-Path $Root 'data.win') -PathType Leaf)){throw 'Select the Bruisers game folder first.'}
    if(@(Get-BruisersGameExecutables $Root).Count -eq 0){throw 'Could not identify the Bruisers executable.'}
    if(@(Get-BruisersProcesses $Root).Count -gt 0){throw 'Save your game and close Bruisers before changing cheats.'}
}
# Changes a few bytes in place. If it is ever interrupted, the state reads as Mixed and can be set again.
function Set-ModGameEdit([string]$Root,[string]$Group,[bool]$Enable){
    Assert-ModCheatClosed $Root
    $path=Join-Path $Root 'data.win'
    $desired='Off';if($Enable){$desired='On'}
    $state=Get-ModGameEditState $path $Group
    if($state -eq $desired){return $false}
    if($state -notin @('On','Off','Mixed')){throw 'This game version is not supported by this option yet. Nothing was changed.'}
    $known=Get-ModKnownBuild
    $before=Get-ModBaseGameHash $path
    if($Enable -and $before -notin (@($known.originalSHA256,$known.patchedSHA256,$known.holidayPatchedSHA256)+@($known.holidayPreviousSHA256))){
        throw 'This game file was changed by something else, or the Enhanced Roster needs an update. Nothing was changed.'
    }
    $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try{
        if((Get-ModStreamEditState $stream $Group) -cne $state){throw 'The game file changed while preparing this option. Try again.'}
        foreach($edit in @($script:ModGameEdits[$Group])){
            $hex=$edit.original;if($Enable){$hex=$edit.enabled}
            $bytes=Convert-ModCheatHex $hex
            $stream.Position=Get-ModEditPosition $edit $stream.Length
            $stream.Write($bytes,0,$bytes.Length)
        }
        $stream.Flush($true)
    }finally{$stream.Dispose()}
    if((Get-ModGameEditState $path $Group) -cne $desired -or (Get-ModBaseGameHash $path) -cne $before){throw 'The game file did not pass its check. Use Roster > Revert / Uninstall to restore the original.'}
    return $true
}
# Launcher startup, game start and installs: Free Punches is gone, so turn it off for anyone who still
# has it on. Quick when there is nothing to do.
function Repair-ModGameEdits([string]$Root){
    $path=Join-Path $Root 'data.win'
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){return}
    if((Get-ModGameEditState $path 'stamina') -in @('On','Mixed')){
        if(Set-ModGameEdit $Root 'stamina' $false){Write-ModLog 'Free Punches was removed from this version, so it was turned off.'}
    }
}
# Roster and pack installs work on the plain game file. Ages are paused again afterward.
function Get-ModPausedAges([string]$Root){
    foreach($group in @('ageMine','ageOthers')){if((Get-ModGameEditState (Join-Path $Root 'data.win') $group) -in @('On','Mixed')){$group}}
}
function Clear-ModPausedAges([string]$Root){foreach($group in @(Get-ModPausedAges $Root)){[void](Set-ModGameEdit $Root $group $false)}}
function Restore-ModPausedAges([string]$Root,[string[]]$Groups){
    foreach($group in $Groups){
        try{if(Set-ModGameEdit $Root $group $true){Write-ModLog 'Age Pause was turned back on after the change.'}}
        catch{Write-ModWarning ('Age Pause could not be turned back on. Use the Cheats tab: '+$_.Exception.Message)}
    }
}
