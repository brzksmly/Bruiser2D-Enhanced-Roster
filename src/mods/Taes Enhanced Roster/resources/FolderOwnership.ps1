# Track only explicitly adopted or loader-created saved slot IDs.
# Native/manual slots are not inferred from name alone. Journals stay local.
function Get-FolderBaseNames {
    $raw=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Tae_Real_Boxers_60.json'))
    $rows=@(ConvertFrom-Json -InputObject $raw)
    if($rows.Count -eq 1 -and $rows[0] -is [array]){$rows=@($rows[0])}
    if($rows.Count -ne 60){throw 'Cannot verify the protected default roster.'}
    $names=@{}
    foreach($row in $rows){$names[[string]$row.nameID]=$true}
    # Protect the corresponding original names/aliases as well.
    $mapping=@(ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'roster-names.json'))))
    foreach($row in $mapping){
        if($names.ContainsKey([string]$row.gameName) -or $names.ContainsKey([string]$row.fullName)){
            foreach($name in @($row.original,$row.gameName,$row.fullName)){if($name){$names[[string]$name]=$true}}
        }
    }
    return $names
}
function Get-ProtectedBaselineIds([string]$BackupDir,[string]$Tag){
    $ids=@{}
    $journal=Join-Path $BackupDir ('settings-original-'+$Tag+'.json')
    if(!(Test-Path -LiteralPath $journal -PathType Leaf)){return $ids}
    try{
        $rec=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($journal))
        if($rec.format -ne 1 -or $rec.tag -cne $Tag -or $rec.sha256 -cnotmatch '^[A-F0-9]{64}$'){throw 'Invalid original settings journal.'}
        $file=Join-Path $BackupDir ('settings-baseline-'+$Tag+'-'+$rec.sha256+'.json')
        if(!(Test-Path -LiteralPath $file -PathType Leaf) -or (Hash $file) -cne $rec.sha256){throw 'Missing or changed original settings backup.'}
        $token=Get-RosterToken (Read-PreservedText $file).text
        foreach($row in $token.rows){if($row.customID){$ids[[string]$row.customID]=$true}}
        Write-ModLog "Protected $($ids.Count) original pre-install slot ID(s)."
    }catch{
        Write-ModWarning ('Could not inspect original roster backup: '+$_.Exception.Message)
        # Without a verified baseline, retain all untracked saved slots.
    }
    return $ids
}
function Test-FolderManagedId([string]$Id){
    return ($Id -cmatch '^\d{4}-\d{2}-\d{2}-\d{1,2}-\d{1,2}-\d{1,2}-\d{6}$')
}
function Get-FolderOwnership([string]$BackupDir,[string]$Tag){
    if($Tag -cnotin @('local','savedata')){throw 'Unrecognized settings location.'}
    $path=Join-Path $BackupDir ('folder-managed-'+$Tag+'.json')
    $entries=@();$before=$null;$ids=@{}
    if(Test-Path -LiteralPath $path -PathType Leaf){
        $before=Hash $path
        $document=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
        if($document.format -ne 1 -or $document.tag -cne $Tag -or $document.entries -isnot [array]){throw 'Invalid folder ownership journal. No roster changes made; keep the journal and backups.'}
        foreach($row in $document.entries){
            $id=[string]$row.id;$name=[string]$row.name
            if(!(Test-FolderManagedId $id) -or [string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 80 -or $name -match '[\x00-\x1f\x7f]' -or $ids.ContainsKey($id)){throw 'Invalid folder ownership entry; no roster changes made.'}
            $ids[$id]=$true
            $entries+=[pscustomobject]@{id=$id;name=$name}
        }
    }
    return [pscustomobject]@{path=$path;tag=$Tag;before=$before;entries=$entries;ids=$ids;changed=$false}
}
function Add-FolderOwnership($State,$Row){
    $id=[string]$Row.customID;$name=[string]$Row.nameID
    if(!(Test-FolderManagedId $id)){throw 'Invalid managed fighter ID.'}
    if($State.ids.ContainsKey($id)){return}
    $State.entries+=([pscustomobject]@{id=$id;name=$name})
    $State.ids[$id]=$true;$State.changed=$true
}
function Save-FolderOwnership($State,[string]$GameRoot,[string]$BackupDir,[int]$ExpectedGamePid=0,[switch]$Strict){
    if(!$State.changed){return}
    $temp=$State.path+'.tmp-'+[Guid]::NewGuid().ToString('N')
    try{
        if($ExpectedGamePid -gt 0){Assert-ExperimentalGameProcess $GameRoot $ExpectedGamePid}else{Assert-CustomGameClosed $GameRoot}
        $doc=[pscustomobject]@{format=1;tag=$State.tag;entries=@($State.entries)}
        [IO.File]::WriteAllText($temp,(ConvertTo-Json -InputObject $doc -Compress -Depth 8),(New-Object System.Text.UTF8Encoding($false)))
        $test=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($temp))
        if($test.entries.Count -ne $State.entries.Count -or $test.format -ne 1 -or $test.tag -cne $State.tag){throw 'Ownership journal preview failed.'}
        for($i=0;$i -lt $State.entries.Count;$i++){
            if($test.entries[$i].id -cne $State.entries[$i].id -or $test.entries[$i].name -cne $State.entries[$i].name){throw 'Ownership journal entry verification failed.'}
        }
        if($State.before){
            $backup=Join-Path $BackupDir ('folder-managed-'+$State.tag+'-'+$State.before+'.bak')
            SaveBackup $State.path $State.before $backup
            ReplaceVerified $temp $State.path $State.before (Hash $temp) $BackupDir
        }else{
            [IO.File]::Move($temp,$State.path)
        }
        Write-ModLog "Managed ownership journal saved: $($State.entries.Count) recorded slot ID(s), $($State.tag)."
    }catch{
        Write-ModWarning ('Could not save folder ownership journal: '+$_.Exception.Message)
        Show-Note 'Untracked fighters are preserved. A future load can explicitly adopt exact matching profiles.'
        if($Strict){throw}
    }finally{
        if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
    }
}
function Test-FolderValueEqual($Left,$Right){
    # GameMaker and PowerShell may represent the same JSON number as 13 or 13.0.
    # Compare exact values and shapes, never approximate ratings or appearances.
    if($null -eq $Left -or $null -eq $Right){return ($null -eq $Left -and $null -eq $Right)}
    if($Left -is [array] -or $Right -is [array]){
        if($Left -isnot [array] -or $Right -isnot [array] -or $Left.Count -ne $Right.Count){return $false}
        for($j=0;$j -lt $Left.Count;$j++){if(!(Test-FolderValueEqual $Left[$j] $Right[$j])){return $false}}
        return $true
    }
    if($Left -is [bool] -or $Right -is [bool]){return ($Left -is [bool] -and $Right -is [bool] -and $Left -eq $Right)}
    if($Left -is [string] -or $Right -is [string]){return ($Left -is [string] -and $Right -is [string] -and $Left -ceq $Right)}
    if($Left -is [ValueType] -and $Right -is [ValueType]){return ([double]$Left -eq [double]$Right)}
    return $false
}
function Test-MatchesFolderProfile($Saved,$Preset){
    if($Saved -isnot [PSCustomObject] -or $Preset -isnot [PSCustomObject]){return $false}
    $a=@($Saved.PSObject.Properties.Name | Where-Object {$_ -cne 'customID'})
    $b=@($Preset.PSObject.Properties.Name | Where-Object {$_ -cne 'customID'})
    if($a.Count -ne $b.Count){return $false}
    foreach($key in $b){
        if($a -cnotcontains $key){return $false}
        if(!(Test-FolderValueEqual $Saved.$key $Preset.$key)){return $false}
    }
    return $true
}
function Get-FolderSyncPlan($Base,$Profiles,$State,$Protected,$BaselineIds,[bool]$SyncManaged){
    $remove=@();$adopt=@();$legacyMissing=@();$legacyAdopt=@()
    if(!$SyncManaged){return [pscustomobject]@{remove=$remove;adopt=$adopt}}
    $byName=@{};$idCounts=@{};$nameCounts=@{}
    foreach($p in $Profiles){$byName[[string]$p.row.nameID]=$p.row}
    foreach($row in $Base.rows){
        $id=[string]$row.customID;$name=[string]$row.nameID
        if(!$idCounts.ContainsKey($id)){$idCounts[$id]=0};$idCounts[$id]++
        if(!$nameCounts.ContainsKey($name)){$nameCounts[$name]=0};$nameCounts[$name]++
    }
    $known=@{};foreach($rec in $State.entries){$known[[string]$rec.id]=[string]$rec.name}
    # These are the specific non-base profiles distributed in older mod builds.
    # They are not proof of ownership: each legacy removal requires explicit approval.
    $legacyNames=@{'Jake Paul'=$true;'Nikolai Valuev'=$true;'Cade Mercer'=$true;'Chuck Norris'=$true}
    $untrackedMissing=0
    for($i=0;$i -lt $Base.rows.Count;$i++){
        $row=$Base.rows[$i];$id=[string]$row.customID;$name=[string]$row.nameID
        if($Protected.ContainsKey($name) -or $BaselineIds.ContainsKey($id) -or [string]::IsNullOrWhiteSpace($id) -or $idCounts[$id] -ne 1){continue}
        if($known.ContainsKey($id)){
            if($known[$id] -cne $name){Write-ModWarning "Previously managed slot renamed; preserving $name.";continue}
            if(!$byName.ContainsKey($name)){$remove+=[pscustomobject]@{index=$i;id=$id;name=$name}}
        }elseif($byName.ContainsKey($name) -and $nameCounts[$name] -eq 1 -and (Test-FolderManagedId $id)){
            if(Test-MatchesFolderProfile $row $byName[$name]){$adopt+=$row}
            elseif($legacyNames.ContainsKey($name)){$legacyAdopt+=$row}
        }elseif(!$byName.ContainsKey($name)){
            $untrackedMissing++
            if($legacyNames.ContainsKey($name) -and $nameCounts[$name] -eq 1){
                $legacyMissing+=[pscustomobject]@{index=$i;id=$id;name=$name}
            }else{Write-ModLog "Untracked missing profile preserved: $name."}
        }
    }
    Write-ModLog "Folder sync: $($Base.rows.Count) saved fighters; $($Profiles.Count) folder profiles; $($State.entries.Count) tracked slots; $($remove.Count) tracked missing; $($legacyMissing.Count) recognized legacy missing; $untrackedMissing untracked missing in total."
    if($adopt.Count -gt 0){
        Show-Page 'Previously Loaded Fighter Profiles'
        foreach($row in $adopt){Show-Note ([string]$row.nameID)}
        Show-Note 'These saved fighters exactly match files in CustomBoxers, but older versions did not record ownership.'
        Show-Note 'Only approve if these are folder-loaded fighters, not fighters you created/imported manually. Protected default fighters are excluded.'
        $choice=Read-Choice 'Track these matching slots for future folder cleanup? (Y/N, Enter = N)' @('Y','N') 'N'
        if($choice -ne 'Y'){$adopt=@()}
    }
    if($legacyAdopt.Count -gt 0){
        Show-Page 'Track Earlier Folder Fighters'
        Show-Note 'These names match earlier folder profiles, but saved stats or appearance differ. Approve only fighters you added through the launcher.'
        foreach($row in $legacyAdopt){
            $choice=Read-Choice "Track $($row.nameID) for future cleanup? (Y/N, Enter = N)" @('Y','N') 'N'
            if($choice -eq 'Y'){$adopt+=$row}
        }
    }
    if($remove.Count -gt 0){
        Show-Page 'Remove Missing Folder Fighters'
        foreach($row in $remove){Show-Note ('Remove: '+$row.name)}
        Show-Note 'These tracked folder fighters no longer have a matching JSON. The settings file is backed up before removal. Default and untracked fighters are kept.'
        $choice=Read-Choice "Remove these $($remove.Count) managed fighter(s)? (Y/N, Enter = N)" @('Y','N') 'N'
        if($choice -ne 'Y'){$remove=@();Show-Note 'Removal skipped. Existing fighters preserved.'}
    }
    if($legacyMissing.Count -gt 0){
        Show-Page 'Remove Earlier Folder Fighters'
        Show-Note 'These known extra fighter names have no JSON in CustomBoxers and were added before slot tracking. They are not automatically owned by the launcher.'
        Show-Note 'Approve each only if you recognize it as a previously folder-loaded fighter. Keep any fighter you manually created.'
        foreach($candidate in $legacyMissing){
            $choice=Read-Choice "Remove $($candidate.name)? (Y/N, Enter = N)" @('Y','N') 'N'
            if($choice -eq 'Y'){$remove+=$candidate;Write-ModLog "Legacy removal explicitly approved: $($candidate.name)."}
            else{Show-Note "Kept: $($candidate.name)."}
        }
    }
    if($remove.Count -eq 0 -and $untrackedMissing -gt 0){
        Show-Note 'Untracked fighters without a matching file are preserved unless individually approved.'
    }
    return [pscustomobject]@{remove=$remove;adopt=$adopt}
}
function Get-RawFolderRows([string]$Value){
    # Get exact existing object bytes; allow nested arrays/objects and escaped quotes.
    $start=-1;$depth=0;$quoted=$false;$escaped=$false
    for($i=1;$i -lt ($Value.Length-1);$i++){
        $ch=$Value[$i]
        if($quoted){
            if($escaped){$escaped=$false;continue}
            if($ch -eq '\'){$escaped=$true;continue}
            if($ch -eq '"'){$quoted=$false}
            continue
        }
        if($depth -eq 0){
            if([char]::IsWhiteSpace($ch) -or $ch -eq ','){continue}
            if($ch -ne '{'){throw 'Unsupported existing fighter row token.'}
            $start=$i;$depth=1;continue
        }
        if($ch -eq '"'){$quoted=$true;continue}
        if($ch -eq '{' -or $ch -eq '['){$depth++}
        elseif($ch -eq '}' -or $ch -eq ']'){
            $depth--
            if($depth -eq 0){if($ch -ne '}' -or $start -lt 0){throw 'Invalid existing fighter row.'};$Value.Substring($start,$i-$start+1);$start=-1}
        }
    }
    if($depth -ne 0 -or $quoted){throw 'Unterminated existing fighter row.'}
}
function Remove-FolderSlots($Base,$Remove){
    if(@($Remove).Count -eq 0){return $Base}
    $raw=@(Get-RawFolderRows $Base.value)
    if($raw.Count -ne $Base.rows.Count){throw 'Existing fighter row tokens could not be verified; no removal made.'}
    $indices=@{};foreach($entry in $Remove){$indices[[int]$entry.index]=$true}
    $keep=@();$keepTokens=@()
    for($i=0;$i -lt $Base.rows.Count;$i++){
        if($indices.ContainsKey($i)){continue}
        $keep+= $Base.rows[$i];$keepTokens+= $raw[$i]
    }
    if($keep.Count -eq 0){throw 'Refusing to remove every saved fighter.'}
    return [pscustomobject]@{rows=$keep;value=('['+($keepTokens -join ',')+']')}
}
