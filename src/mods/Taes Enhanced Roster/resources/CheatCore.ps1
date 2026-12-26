# Verified save fields and exact bytecode literals from the inspected build.
$script:CheatStaminaEdits=@(
    @{offset=0x37A198;original='000000000000E03F';enabled='0000000000000000'},
    @{offset=0x37A1C4;original='9A9999999999E93F';enabled='0000000000000000'},
    @{offset=0x37A1F0;original='01000F84';enabled='00000F84'}
)
# The Holiday Pack version of data.win holds the same bytes 668 later.
function Get-ModStaminaShift([long]$Length){if($Length -eq 525008202){return 668};return 0}
function Convert-ModCheatHex([string]$Hex){
    $bytes=New-Object byte[] ($Hex.Length/2)
    for($i=0;$i -lt $bytes.Length;$i++){$bytes[$i]=[Convert]::ToByte($Hex.Substring($i*2,2),16)}
    return ,$bytes
}
function Get-ModStaminaPatchState([string]$Path){
    if(!(Test-Path -LiteralPath $Path -PathType Leaf)){return 'Unavailable'}
    $original=0;$enabled=0;$stream=$null
    try{
        $stream=[IO.File]::Open($Path,'Open','Read','ReadWrite')
        $shift=Get-ModStaminaShift $stream.Length
        foreach($edit in $script:CheatStaminaEdits){
            $buf=New-Object byte[] ($edit.original.Length/2)
            $stream.Position=$edit.offset+$shift
            if($stream.Read($buf,0,$buf.Length) -ne $buf.Length){return 'Unsupported'}
            $hex=[BitConverter]::ToString($buf).Replace('-','')
            if($hex -ceq $edit.original){$original++}elseif($hex -ceq $edit.enabled){$enabled++}else{return 'Unsupported'}
        }
        if($original -eq $script:CheatStaminaEdits.Count){return 'Off'}
        if($enabled -eq $script:CheatStaminaEdits.Count){return 'On'}
        return 'Mixed'
    }catch{return 'Unavailable'}finally{if($stream){$stream.Dispose()}}
}
function Get-ModCareerCheatSlots {
    $folder=Join-Path $env:LOCALAPPDATA 'new_boxing_game_0_1\savedata'
    if(Test-Path -LiteralPath $folder -PathType Container){
        Get-ChildItem -LiteralPath $folder -File -Filter 'slot_*.json' | Where-Object {$_.Name -match '^slot_[0-9]+\.json$' -and !(($_.Attributes -band [IO.FileAttributes]::ReparsePoint))} | Sort-Object Name
    }
}
function Get-ModCheatScalar([string]$Raw,[string]$Field){
    if($Field -notin @('cash','skillPoints')){throw 'Unsupported career cheat.'}
    $save=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
    if(!$save.careerID -or !$save.fighterPlayer -or !$save.PSObject.Properties[$Field]){throw 'Unrecognized or empty career slot.'}
    $rx=[regex]::new('"'+$Field+'"\s*:\s*(?<value>-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)(?=\s*[,}])')
    $m=$rx.Matches($Raw)
    if($m.Count -ne 1){throw 'Expected exactly one numeric career field.'}
    $v=$m[0].Groups['value']
    $number=0.0
    if(![double]::TryParse($v.Value,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$number) -or [double]::IsNaN($number) -or [double]::IsInfinity($number) -or $number -ne [double]$save.PSObject.Properties[$Field].Value){throw 'Career field could not be validated.'}
    return [pscustomobject]@{Value=$number;Token=$v.Value;Index=$v.Index;Length=$v.Length;CareerID=[string]$save.careerID}
}
function Get-ModCheatBackupDir([string]$Root){
    if([string]::IsNullOrWhiteSpace($Root)){throw 'Select a valid Bruisers game folder.'}
    $rootPath=[IO.Path]::GetFullPath($Root)
    return (Join-Path $rootPath 'mods\Taes Enhanced Roster\backups\cheats')
}
function Get-ModCheatReceiptPath([string]$BackupDir,[string]$Slot,[string]$Field){
    if($Slot -notmatch '^slot_[0-9]+\.json$' -or $Field -notin @('cash','skillPoints')){throw 'Invalid career cheat receipt selection.'}
    return (Join-Path $BackupDir ($Slot+'.'+$Field+'.receipt.json'))
}
function Get-ModCheatFileHash([string]$Path){return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()}
function Assert-ModCheatClosed([string]$Root){
    if(!(Test-Path -LiteralPath (Join-Path $Root 'data.win') -PathType Leaf)){throw 'Select the Bruisers game folder first.'}
    if(@(Get-BruisersGameExecutables $Root).Count -eq 0){throw 'Could not identify the Bruisers executable.'}
    if(@(Get-BruisersProcesses $Root).Count -gt 0){throw 'Save your game and close Bruisers before changing cheats.'}
}
function Invoke-ModCareerCheat([string]$Root,[string]$Slot,[string]$Field,[bool]$Enable){
    Assert-ModCheatClosed $Root
    $matches=@(Get-ModCareerCheatSlots | Where-Object {$_.Name -ceq $Slot})
    if($matches.Count -ne 1){throw 'Select an existing career slot.'}
    $path=$matches[0].FullName
    $backupDir=Get-ModCheatBackupDir $Root
    [void][IO.Directory]::CreateDirectory($backupDir)
    $receiptPath=Get-ModCheatReceiptPath $backupDir $Slot $Field
    $raw=[IO.File]::ReadAllText($path)
    $hash=Get-ModCheatFileHash $path
    $current=Get-ModCheatScalar $raw $Field
    $receipt=$null
    if(Test-Path -LiteralPath $receiptPath -PathType Leaf){$receipt=ConvertFrom-Json ([IO.File]::ReadAllText($receiptPath))}
    if($Enable){
        $target=if($Field -eq 'cash'){100000000}else{100}
        if($current.Value -ge $target){return "Already at or above $target; no change made."}
        if($receipt){throw 'A prior cheat receipt exists. Disable it first; if you have spent/earned money or points, use Keep Current Progress to clear the receipt.'}
        $next=[string]$target
        $newReceipt=[ordered]@{careerID=$current.CareerID;field=$Field;original=$current.Token;applied=$next}
    }else{
        if(!$receipt){return 'No active restoration receipt for this slot and cheat.'}
        if($receipt.careerID -cne $current.CareerID -or $receipt.field -cne $Field){throw 'The saved career changed. Keep Current Progress to clear the stale receipt.'}
        if($current.Value -ne [double]$receipt.applied){throw 'The value changed during gameplay. To protect your progress, restoration was refused. Use Keep Current Progress to clear the receipt.'}
        $next=[string]$receipt.original
        if($next -notmatch '^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?$'){throw 'Invalid original value in restoration receipt.'}
    }
    $candidate=$raw.Substring(0,$current.Index)+$next+$raw.Substring($current.Index+$current.Length)
    $checked=Get-ModCheatScalar $candidate $Field
    if($checked.CareerID -cne $current.CareerID -or $checked.Value -ne [double]::Parse($next,[Globalization.CultureInfo]::InvariantCulture)){throw 'Candidate validation failed.'}
    $id=[Guid]::NewGuid().ToString('N')
    $temp=Join-Path (Split-Path -Parent $path) ('.tae-cheat-'+$id+'.tmp')
    $backup=Join-Path $backupDir ($Slot+'.'+$Field+'.'+$id+'.bak')
    $localBackup=Join-Path (Split-Path -Parent $path) ('.tae-cheat-'+$id+'.rollback')
    $receiptCreated=$false
    $receiptTemp=$receiptPath+'.tmp-'+$id
    try{
        [IO.File]::WriteAllText($temp,$candidate,[Text.UTF8Encoding]::new($false))
        Assert-ModCheatClosed $Root
        if((Get-ModCheatFileHash $path) -cne $hash -or [IO.File]::ReadAllText($path) -cne $raw){throw 'Save changed while preparing the cheat. No changes made.'}
        # Save a recovery copy outside the game's save directory; File.Replace then stays on the save's volume.
        [IO.File]::Copy($path,$backup,$false)
        if((Get-ModCheatFileHash $backup) -cne $hash){throw 'Backup verification failed.'}
        if($Enable){
            [IO.File]::WriteAllText($receiptTemp,($newReceipt | ConvertTo-Json -Compress),[Text.UTF8Encoding]::new($false))
            [IO.File]::Move($receiptTemp,$receiptPath)
            $receiptCreated=$true
        }
        try{[IO.File]::Replace($temp,$path,$localBackup)}catch{if($receiptCreated){Remove-Item -LiteralPath $receiptPath -Force};throw}
        $written=[IO.File]::ReadAllText($path)
        if($written -cne $candidate -or (Get-ModCheatScalar $written $Field).Value -ne $checked.Value){throw 'Post-write verification failed. Original recovery copies retained.'}
        if(Test-Path -LiteralPath $localBackup){Remove-Item -LiteralPath $localBackup -Force}
        if(!$Enable){Remove-Item -LiteralPath $receiptPath -Force}
        return "$Field changed from $($current.Token) to $next. Original save backed up."
    }finally{
        if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}
        if(Test-Path -LiteralPath $receiptTemp){Remove-Item -LiteralPath $receiptTemp -Force}
    }
}
function Clear-ModCareerCheatReceipt([string]$Root,[string]$Slot,[string]$Field){
    Assert-ModCheatClosed $Root
    if($Slot -notmatch '^slot_[0-9]+\.json$'){throw 'Select a career slot.'}
    $dir=Get-ModCheatBackupDir $Root
    $path=Get-ModCheatReceiptPath $dir $Slot $Field
    if(Test-Path -LiteralPath $path -PathType Leaf){Remove-Item -LiteralPath $path -Force}
    return 'Restoration receipt cleared; current career progress and backups kept.'
}
function Invoke-ModStaminaCheat([string]$Root,[bool]$Enable){
    Assert-ModCheatClosed $Root
    $path=Join-Path $Root 'data.win'
    $state=Get-ModStaminaPatchState $path
    $desired=if($Enable){'On'}else{'Off'}
    if($state -eq $desired){return "Free Punches is already $desired."}
    if($state -notin @('On','Off')){throw 'Unsupported or partially patched game data. No changes made.'}
    $known=ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json')))
    $hash=Get-ModCheatFileHash $path
    $allowed=@($known.originalSHA256,$known.patchedSHA256,$known.previousEditorPatchedSHA256,$known.previousNativePatchedSHA256,$known.previousPatchedSHA256,$known.legacyPatchedSHA256,$known.holidayPatchedSHA256)
    if((Get-Item -LiteralPath $path).Length -notin @($known.size,$known.holidaySize)){throw 'Game build size does not match the inspected build.'}
    if($Enable -and $hash -notin $allowed){throw 'Unrecognized game build or another data.win mod is installed. No changes made.'}
    $id=[Guid]::NewGuid().ToString('N')
    $temp=Join-Path $Root ('.tae-stamina-'+$id+'.tmp')
    # Held only until the changed file passes its check. Disabling restores the exact previous bytes.
    $backup=Join-Path $Root ('.tae-stamina-'+$id+'.bak')
    try{
        [IO.File]::Copy($path,$temp,$false)
        if((Get-ModCheatFileHash $temp) -cne $hash){throw 'Game data changed during copy.'}
        $fs=[IO.File]::Open($temp,'Open','ReadWrite','None')
        try{
            foreach($edit in $script:CheatStaminaEdits){
                $hex=if($Enable){$edit.enabled}else{$edit.original}
                $bytes=Convert-ModCheatHex $hex
                $fs.Position=$edit.offset+(Get-ModStaminaShift $fs.Length);$fs.Write($bytes,0,$bytes.Length)
            }
            $fs.Flush($true)
        }finally{$fs.Dispose()}
        if((Get-ModStaminaPatchState $temp) -ne $desired){throw 'Patch verification failed.'}
        $expected=Get-ModCheatFileHash $temp
        if(!$Enable -and $expected -notin $allowed){throw 'Restored game data does not match an inspected roster/base build.'}
        Assert-ModCheatClosed $Root
        if((Get-ModCheatFileHash $path) -cne $hash){throw 'Game data changed while preparing the cheat.'}
        [IO.File]::Replace($temp,$path,$backup)
        if((Get-ModCheatFileHash $path) -cne $expected -or (Get-ModCheatFileHash $backup) -cne $hash){throw 'Game data post-write verification failed. The backup was retained; do not launch the game until reviewed.'}
        Remove-Item -LiteralPath $backup -Force
        return "Free Punches (Experimental) is $desired. Game data checked; restart Bruisers to test."
    }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
}
