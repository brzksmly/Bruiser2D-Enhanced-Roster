# Opt-in batch add or tracked removal live test, exact inspected build.
# No process injection, binary changes, force-close, or automatic retry.
function Assert-ExperimentalGameProcess([string]$GameRoot,[int]$ExpectedGamePid){
    $active=@(Get-BruisersProcesses $GameRoot)
    if($ExpectedGamePid -le 0 -or $active.Count -ne 1 -or $active[0].Id -ne $ExpectedGamePid){
        throw 'Experimental reload requires the same single running Bruisers instance. No automatic restart or retry.'
    }
    $p=$active[0];$p.Refresh()
    if($p.HasExited -or $p.MainWindowHandle -eq [IntPtr]::Zero){throw 'The verified Bruisers window is not ready.'}
}
function Assert-ExperimentalSettingsStable([string]$GameRoot,[int]$ExpectedGamePid,[string]$Target,[string]$Before){
    Assert-ExperimentalGameProcess $GameRoot $ExpectedGamePid
    if((Hash $Target) -ne $Before){throw 'The live settings file changed; no experimental write will be attempted.'}
    Start-Sleep -Seconds 2
    Assert-ExperimentalGameProcess $GameRoot $ExpectedGamePid
    if((Hash $Target) -ne $Before){throw 'The live settings file is not stable. Use the regular load-and-restart option.'}
}
function Get-ExperimentalSettings([string]$Target){
    $before=Hash $Target
    $data=Read-PreservedText $Target
    $doc=ConvertFrom-Json -InputObject $data.text
    if($doc.PSObject.Properties.Name -cnotcontains 'version_id' -or $doc.PSObject.Properties.Name -cnotcontains 'difficulty' -or $doc.PSObject.Properties.Name -cnotcontains 'fullscreen'){throw 'Unrecognized game settings document.'}
    $token=Get-RosterToken $data.text
    if($null -eq $token -or $token.rows.Count -lt 1 -or $token.rows.Count -gt 200){throw 'Experimental reload requires a populated saved custom roster at or below the 200-slot safety cap.'}
    if((Hash $Target) -ne $before){throw 'Settings changed during the read. Use the normal folder loader.'}
    return [pscustomobject]@{before=$before;data=$data;token=$token}
}
function Test-ExperimentalSavedRoster([string]$GameRoot,[int]$ExpectedGamePid,[string]$Target,$Expected,[string]$Checkpoint){
    try{
        Assert-ExperimentalGameProcess $GameRoot $ExpectedGamePid
        $after=Get-RosterToken (Read-PreservedText $Target).text
        if($null -eq $after){throw 'The saved custom roster is missing.'}
        if($after.rows.Count -ne $Expected.Count){throw "Saved count is now $($after.rows.Count), expected $($Expected.Count)."}
        for($i=0;$i -lt $Expected.Count;$i++){
            $prior=$Expected[$i];$current=$after.rows[$i]
            if([string]$prior.nameID -cne [string]$current.nameID -or [string]$prior.customID -cne [string]$current.customID){throw "Saved slot IDs or names changed at slot $i."}
            if($prior.skill -isnot [array] -or $current.skill -isnot [array] -or $prior.skill.Length -ne $current.skill.Length){throw 'Saved fighter skills changed.'}
            for($j=0;$j -lt $prior.skill.Length;$j++){
                if([double]$prior.skill[$j] -ne [double]$current.skill[$j]){throw 'Saved fighter skill values changed.'}
            }
        }
        Show-OK "$Checkpoint : same game process; $($after.rows.Count) saved fighter slots verified."
        Write-ModLog "Hot reload checkpoint: $Checkpoint; saved roster verified; game PID $ExpectedGamePid."
        return $true
    }catch{
        Write-ModWarning ("Hot reload checkpoint $Checkpoint : "+$_.Exception.Message)
        return $false
    }
}
function Get-ExperimentalAddCandidates($Base,$Profiles,$Protected){
    if($Base.rows.Count -ge 200){return}
    $seen=@{};foreach($row in $Base.rows){$seen[[string]$row.nameID]=$true}
    foreach($profileEntry in $Profiles){
        $name=[string]$profileEntry.row.nameID
        if(!$seen.ContainsKey($name) -and !$Protected.ContainsKey($name)){
            [pscustomobject]@{name=$name;preset=$profileEntry.row;file=$profileEntry.file}
        }
    }
}
function Get-ExperimentalRemoveCandidates($Base,$Profiles,$Ownership,$Protected,$BaselineIds){
    # Only tracked IDs, with the original exact name and no JSON anywhere
    # in the folder. Never infer legacy ownership or remove a base fighter.
    if($Base.rows.Count -le 60){return}
    $present=@{};foreach($entry in $Profiles){$present[[string]$entry.row.nameID]=$true}
    $owned=@{};foreach($entry in $Ownership.entries){$owned[[string]$entry.id]=[string]$entry.name}
    $idCounts=@{};$nameCounts=@{}
    foreach($row in $Base.rows){
        $id=[string]$row.customID;$name=[string]$row.nameID
        if(!$idCounts.ContainsKey($id)){$idCounts[$id]=0};$idCounts[$id]++
        if(!$nameCounts.ContainsKey($name)){$nameCounts[$name]=0};$nameCounts[$name]++
    }
    for($i=0;$i -lt $Base.rows.Count;$i++){
        $row=$Base.rows[$i];$id=[string]$row.customID;$name=[string]$row.nameID
        if($Protected.ContainsKey($name) -or $BaselineIds.ContainsKey($id) -or $present.ContainsKey($name)){continue}
        if(!(Test-FolderManagedId $id) -or !$owned.ContainsKey($id) -or $owned[$id] -cne $name){continue}
        if($idCounts[$id] -ne 1 -or $nameCounts[$name] -ne 1){continue}
        [pscustomobject]@{index=$i;id=$id;name=$name}
    }
}
function Select-ExperimentalBatch($Candidates,[string]$Action,[int]$MaxCount){
    if(@($Candidates).Count -eq 0 -or $MaxCount -le 0){return}
    Show-Page "Choose Fighters To $Action" -Color Yellow
    $allowed=@('0')
    for($i=0;$i -lt $Candidates.Count;$i++){
        $key=[string]($i+1);$allowed+=$key
        $help='';if($Action -eq 'Add'){$help=[string]$Candidates[$i].file}
        Show-Option $key ([string]$Candidates[$i].name) $help -KeyColor Yellow
    }
    if($Candidates.Count -gt 1 -and $Candidates.Count -le $MaxCount){
        $allowed+='A';Show-Option 'A' "$Action All $($Candidates.Count) Eligible Fighters" -KeyColor Yellow
    }
    if($Candidates.Count -gt $MaxCount){
        Show-Note "Select at most $MaxCount fighter(s) to stay within the experimental safety limits."
    }
    Show-Option '0' 'Cancel'
    while($true){
        if($script:ModGuiEnabled){$answer=Show-ModGuiBatch $Candidates $Action $MaxCount ($allowed -contains 'A')}
        else{$answer=(Read-Host '  Enter fighter number(s), e.g. 1,3,4; A for all when shown; 0 to cancel (Enter = cancel)').Trim()}
        if(!$answer -or $answer -eq '0'){Write-ModLog 'Hot reload fighter selection cancelled.';return}
        if($answer -ieq 'A' -and $allowed -contains 'A'){
            Write-ModLog "Hot reload selected all $($Candidates.Count) eligible fighters."
            return $Candidates
        }
        if($answer -notmatch '^\d+(?:\s*,\s*\d+)*$'){Show-Note 'Enter numbers separated by commas, A when shown, or 0.';continue}
        $picks=@();$used=@{};$valid=$true
        foreach($part in ($answer -split ',')){
            $n=0
            if(![int]::TryParse($part.Trim(),[ref]$n) -or $n -lt 1 -or $n -gt $Candidates.Count){$valid=$false;break}
            if(!$used.ContainsKey($n)){$used[$n]=$true;$picks+=$Candidates[$n-1]}
        }
        if(!$valid -or $picks.Count -lt 1 -or $picks.Count -gt $MaxCount){
            Show-Note "Choose valid fighter numbers, up to $MaxCount unique choices."
            continue
        }
        Write-ModLog "Hot reload selected $($picks.Count) fighter(s)."
        return $picks
    }
}
function Start-ExperimentalFolderReload([string]$GameRoot,[string]$BackupDir,[int]$ExpectedGamePid){
    Assert-ExperimentalGameProcess $GameRoot $ExpectedGamePid
    $folder=Join-Path (Join-Path $GameRoot 'mods\Taes Enhanced Roster') 'CustomBoxers'
    $profiles=@(Get-BoxerFolderProfiles $folder)
    $protected=Get-FolderBaseNames
    $choices=@()
    foreach($entry in @(Get-SettingsTargets)){
        if(!(Test-Path -LiteralPath $entry.path -PathType Leaf)){continue}
        try{
            $initial=Get-ExperimentalSettings $entry.path
            $choices+=[pscustomobject]@{entry=$entry;initial=$initial}
        }catch{Write-ModWarning ('Settings candidate skipped: '+$_.Exception.Message)}
    }
    if($choices.Count -ne 1){throw 'Experimental mode requires exactly one compatible settings file and a populated roster. Use option 3 or 4 otherwise.'}
    $chosen=$choices[0];$target=$chosen.entry.path
    $ownership=Get-FolderOwnership $BackupDir $chosen.entry.tag
    $baselineIds=Get-ProtectedBaselineIds $BackupDir $chosen.entry.tag
    $adds=@(Get-ExperimentalAddCandidates $chosen.initial.token $profiles $protected)
    $removes=@(Get-ExperimentalRemoveCandidates $chosen.initial.token $profiles $ownership $protected $baselineIds)
    $initialCount=$chosen.initial.token.rows.Count
    Write-ModLog "Hot reload preview: $initialCount saved fighters; $($adds.Count) add candidates; $($removes.Count) tracked removal candidates."
    if($adds.Count -eq 0 -and $removes.Count -eq 0){
        Show-Note 'No eligible additions or tracked removals. Add a compatible new JSON, or move/delete a managed fighter JSON.'
        Show-Note 'Untracked older fighters, present JSONs, and protected default fighters are not eligible for live removal. Use option 3 or 4 for legacy cleanup.'
        return 'Skipped'
    }
    Show-Page 'Experimental Hot Reload' -Color Yellow
    $allowed=@('0')
    if($adds.Count -gt 0){Show-Option '1' "Add New Folder Fighters ($($adds.Count))" -KeyColor Yellow;$allowed+='1'}
    if($removes.Count -gt 0){Show-Option '2' "Remove Missing Managed Fighters ($($removes.Count))" -KeyColor Yellow;$allowed+='2'}
    Show-Option '0' 'Cancel'
    $mode=Read-Choice 'Choose action (Enter = cancel)' $allowed '0'
    if($mode -eq '0'){return 'Skipped'}
    if($mode -eq '1'){
        $action='Add'
        $selected=@(Select-ExperimentalBatch $adds $action (200-$initialCount))
        $delta=$selected.Count
    }else{
        $action='Remove'
        $selected=@(Select-ExperimentalBatch $removes $action ($initialCount-60))
        $delta=-$selected.Count
    }
    if($selected.Count -eq 0){return 'Skipped'}
    Show-Page "Confirm Hot Reload $action" -Color Yellow
    foreach($entry in $selected){Show-Note "$action : $($entry.name)"}
    Show-Note "Planned saved Custom count: $initialCount -> $($initialCount+$delta). Settings will be backed up; all other fighter slots are preserved."
    if($action -eq 'Remove'){
        Show-Note 'For the first removal test, one fighter is recommended. Never use a Custom fighter in the disposable fight, even if it is not being removed.'
    }
    $confirm=Read-Choice "$action these $($selected.Count) fighter(s) in the live test? (Y/N, Enter = N)" @('Y','N') 'N'
    if($confirm -ne 'Y'){Show-Note 'Test cancelled. No settings changed.';return 'Skipped'}
    Show-Page 'Prepare Pause Menu Reload Test' -Color Yellow
    Show-Note '1. Switch to Bruisers and start a disposable Quick Play exhibition fight using the regular (non-Custom) roster for BOTH boxers. Do NOT use a career or a fight you want to keep.'
    Show-Note '2. Keep Bruisers and this launcher visible side by side in windowed mode. You can pause the disposable fight while preparing.'
    Show-Note '3. After confirming, you have 8 seconds to switch back to the fight and resume it so Pause is CLOSED. Wait for the launcher to display Open Pause Now, then open Pause.'
    Show-Note 'Creating Pause runs the native settings loader in the inspected build. The running game can still overwrite cached settings; this test is experimental.'
    $ready=Read-Choice 'Disposable non-Custom Quick Play fight ready and both windows visible? (Y/N, Enter = N)' @('Y','N') 'N'
    if($ready -ne 'Y'){Show-Note 'Test cancelled. No settings changed.';return 'Skipped'}
    Show-Note 'Switch back and resume the fight now. Staging begins in 8 seconds.'
    Start-Sleep -Seconds 8
    Assert-ExperimentalGameProcess $GameRoot $ExpectedGamePid
    $fresh=Get-ExperimentalSettings $target
    $base=$fresh.token;$before=$fresh.before
    # Revalidate folder contents and exact slots after the countdown. Never
    # rely on stale file data or position indexes from the preview.
    $freshProfiles=@(Get-BoxerFolderProfiles $folder)
    $ownership=Get-FolderOwnership $BackupDir $chosen.entry.tag
    $newRows=@()
    if($action -eq 'Add'){
        if($base.rows.Count+$selected.Count -gt 200){throw 'Selected additions exceed the safety cap.'}
        $current=@(Get-ExperimentalAddCandidates $base $freshProfiles $protected)
        $ids=@{}
        foreach($row in $base.rows){if($row.customID){$ids[[string]$row.customID]=$true}}
        foreach($id in $ownership.ids.Keys){$ids[$id]=$true}
        $tokens=@()
        foreach($entry in $selected){
            $match=@($current | Where-Object {$_.name -ceq $entry.name})
            if($match.Count -ne 1 -or !(Test-MatchesFolderProfile $entry.preset $match[0].preset)){
                throw "The selected profile changed or is already present: $($entry.name). No live write made."
            }
            $new=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $match[0].preset -Compress -Depth 100)
            if($new.PSObject.Properties.Name -ccontains 'customID'){$new.PSObject.Properties.Remove('customID')}
            do{$id=(Get-Date).ToString('yyyy-MM-dd-H-m-s')+'-'+(Get-Random -Minimum 100000 -Maximum 1000000)}while($ids.ContainsKey($id))
            $new | Add-Member -NotePropertyName 'customID' -NotePropertyValue $id
            $ids[$id]=$true
            $newRows+=$new
            $tokens+= (ConvertTo-Json -InputObject $new -Compress -Depth 100)
        }
        $value=$base.value.Substring(0,$base.value.Length-1)+','+($tokens -join ',')+']'
        $expected=@($base.rows)+@($newRows)
    }else{
        if($base.rows.Count-$selected.Count -lt 60){throw 'Live removal would take the saved roster below the protected 60-slot safety floor. Use option 3 or 4.'}
        $baselineIds=Get-ProtectedBaselineIds $BackupDir $chosen.entry.tag
        $current=@(Get-ExperimentalRemoveCandidates $base $freshProfiles $ownership $protected $baselineIds)
        $actual=@()
        foreach($entry in $selected){
            $match=@($current | Where-Object {$_.id -ceq $entry.id -and $_.name -ceq $entry.name})
            if($match.Count -ne 1){throw "The selected slot is no longer eligible for removal: $($entry.name). No live write made."}
            $actual+=$match[0]
        }
        $retained=Remove-FolderSlots $base $actual
        $value=$retained.value
        $expected=@($retained.rows)
    }
    $updated=Set-RosterToken $fresh.data.text $base ([pscustomobject]@{value=$value})
    $verified=Get-RosterToken $updated
    if($verified.rows.Count -ne $expected.Count -or $expected.Count -ne ($base.rows.Count+$delta)){throw 'Experimental candidate count failed verification.'}
    for($i=0;$i -lt $expected.Count;$i++){
        if((ConvertTo-Json -InputObject $verified.rows[$i] -Compress -Depth 100) -cne (ConvertTo-Json -InputObject $expected[$i] -Compress -Depth 100)){throw "Experimental roster candidate failed at slot $i."}
    }
    Assert-ExperimentalSettingsStable $GameRoot $ExpectedGamePid $target $before
    $backup=Join-Path $BackupDir ('settings-recovery-'+$chosen.entry.tag+'-'+$before+'.json')
    SaveBackup $target $before $backup
    $tmp=$target+'.tae-hot-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::WriteAllText($tmp,$updated,$fresh.data.codec)
        if((Read-PreservedText $tmp).text -cne $updated){throw 'Experimental candidate file failed verification.'}
        # New IDs are journaled before the saved roster write. Removed IDs
        # remain in ownership history for recovery; absent slots do not match.
        if($action -eq 'Add'){
            foreach($new in $newRows){Add-FolderOwnership $ownership $new}
            Save-FolderOwnership $ownership $GameRoot $BackupDir -ExpectedGamePid $ExpectedGamePid -Strict
        }
        Assert-ExperimentalSettingsStable $GameRoot $ExpectedGamePid $target $before
        ReplaceVerified $tmp $target $before (Hash $tmp) (Split-Path -Parent $target)
        Show-OK "$($selected.Count) fighter(s) staged for $action. Expected Custom count: $($expected.Count)."
        Write-ModLog "Experimental $action : $($base.rows.Count) -> $($expected.Count) saved slots; PID $ExpectedGamePid; pause hook not yet tested."
        foreach($entry in $selected){Write-ModLog "Experimental $action : $($entry.name)."}
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}
    Show-Page 'Open Pause Now' -Color Yellow
    Show-Note 'Open the disposable Quick Play fight Pause menu NOW, then leave it open while returning here. Do not change settings.'
    $paused=Read-Choice 'Did you open the Pause menu AFTER the fighters were staged? (Y/N, Enter = N)' @('Y','N') 'N'
    if($paused -ne 'Y'){Write-ModWarning 'Pause trigger not confirmed. No further live settings writes. Use option 4 if needed.';return 'Unverified'}
    $pauseOk=Test-ExperimentalSavedRoster $GameRoot $ExpectedGamePid $target $expected 'After Pause'
    if(!$pauseOk){Show-Note 'The saved roster did not survive the Pause checkpoint. No further live settings write will be attempted. Use option 4 after returning to the main menu.';return 'Unverified'}
    Show-Page 'Check Quick Play Custom' -Color Yellow
    Show-Note "Leave the disposable match using the game's normal menu (not a restart). Return to the main menu, enter Quick Play and select Custom."
    Show-Note "Expected saved count: $($expected.Count)."
    if($action -eq 'Add'){
        foreach($entry in $selected){Show-Note "Should appear: $($entry.name)"}
        $visible=Read-Choice 'Did ALL selected new fighters appear without restarting? (Y/N, Enter = N)' @('Y','N') 'N'
    }else{
        foreach($entry in $selected){Show-Note "Should be gone: $($entry.name)"}
        $visible=Read-Choice 'Did ALL selected fighters disappear without restarting? (Y/N, Enter = N)' @('Y','N') 'N'
    }
    $finalOk=Test-ExperimentalSavedRoster $GameRoot $ExpectedGamePid $target $expected 'After Custom Check'
    if($visible -eq 'Y' -and $finalOk){Show-OK "User confirmed hot reload $action in the same running game process.";return 'Installed'}
    if($visible -eq 'Y'){Show-Note 'User reported the in-game change, but saved slot verification failed. Hot reload remains unverified.'}
    else{Show-Note 'In-game refresh not confirmed. The test will not write again.'}
    Show-Note 'Use option 4 (or 3 then 5) for reliable loading. Recovery backups are retained.'
    return 'Unverified'
}
