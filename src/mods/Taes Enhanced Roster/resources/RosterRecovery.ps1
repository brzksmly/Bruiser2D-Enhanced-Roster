# Dot-sourced by RosterMod.ps1. Only the customFighters settings value is restored;
# all other settings and career saves remain byte-for-byte unchanged.
function Get-SettingsTargets {
    if([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)){return}
    $base=Join-Path $env:LOCALAPPDATA 'new_boxing_game_0_1'
    [pscustomobject]@{tag='local';path=(Join-Path $base 'settings.json')}
    [pscustomobject]@{tag='savedata';path=(Join-Path $base 'savedata\settings.json')}
}
function Get-RosterToken([string]$Raw) {
    $doc=ConvertFrom-Json -InputObject $Raw
    if($null -eq $doc -or $doc -isnot [PSCustomObject]){throw 'Unsupported settings JSON.'}
    if($doc.PSObject.Properties.Name -cnotcontains 'customFighters'){return $null}
    if($doc.customFighters -isnot [array]){throw 'Unsupported customFighters value.'}
    $matches=[regex]::Matches($Raw,'"customFighters"\s*:\s*\[')
    if($matches.Count -ne 1){throw 'Ambiguous customFighters field.'}
    $match=$matches[0];$start=$match.Index+$match.Length-1
    $depth=0;$quoted=$false;$escaped=$false;$end=-1
    for($i=$start;$i -lt $Raw.Length;$i++){
        $ch=$Raw[$i]
        if($quoted){
            if($escaped){$escaped=$false;continue}
            if($ch -eq '\'){$escaped=$true;continue}
            if($ch -eq '"'){$quoted=$false}
            continue
        }
        if($ch -eq '"'){$quoted=$true;continue}
        if($ch -eq '['){$depth++}
        elseif($ch -eq ']'){$depth--;if($depth -eq 0){$end=$i+1;break}}
    }
    if($end -lt 0){throw 'Unterminated customFighters array.'}
    return [pscustomobject]@{keyStart=$match.Index;start=$start;end=$end;value=$Raw.Substring($start,$end-$start);rows=$doc.customFighters}
}
function Set-RosterToken([string]$Raw,$Current,$Baseline){
    if($null -ne $Baseline){
        if($null -ne $Current){return $Raw.Substring(0,$Current.start)+$Baseline.value+$Raw.Substring($Current.end)}
        $close=$Raw.LastIndexOf('}')
        if($close -lt 0){throw 'Missing settings object terminator.'}
        $doc=ConvertFrom-Json -InputObject $Raw
        $comma='';if(@($doc.PSObject.Properties).Count -gt 0){$comma=','}
        return $Raw.Substring(0,$close)+$comma+'"customFighters":'+$Baseline.value+$Raw.Substring($close)
    }
    if($null -eq $Current){return $Raw}
    # Remove just the key/value and one delimiter, so the game can initialize
    # its own default roster. Retain all other settings bytes.
    $after=$Current.end
    while($after -lt $Raw.Length -and [char]::IsWhiteSpace($Raw[$after])){$after++}
    if($after -lt $Raw.Length -and $Raw[$after] -eq ','){
        return $Raw.Remove($Current.keyStart,$after+1-$Current.keyStart)
    }
    $before=$Current.keyStart-1
    while($before -ge 0 -and [char]::IsWhiteSpace($Raw[$before])){$before--}
    if($before -ge 0 -and $Raw[$before] -eq ','){return $Raw.Remove($before,$Current.end-$before)}
    return $Raw.Remove($Current.keyStart,$Current.end-$Current.keyStart)
}
function Get-EnhancedNameSet {
    $rows=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'roster-names.json')))
    $names=@{};$originals=@{}
    foreach($row in $rows){$originals[[string]$row.original]=$true}
    foreach($row in $rows){foreach($name in @($row.gameName,$row.fullName)){if($name -and !$originals.ContainsKey([string]$name)){$names[[string]$name]=$true}}}
    $profiles=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'career-identities.json')))
    foreach($row in $profiles.profiles){if(!$originals.ContainsKey([string]$row.name)){$names[[string]$row.name]=$true}}
    $names['Kimbo Slice']=$true
    return $names
}
function Count-EnhancedSettingsNames($Token){
    if($null -eq $Token){return 0}
    $names=Get-EnhancedNameSet;$count=0
    foreach($fighter in $Token.rows){
        $name=[regex]::Replace([string]$fighter.nameID,'\s+\((?:Pro|BK|Amateur)(?: [0-9]+)?\)$','','IgnoreCase')
        if($names.ContainsKey($name)){$count++}
    }
    return $count
}
function Read-PreservedText([string]$Path){
    $bytes=[IO.File]::ReadAllBytes($Path)
    $bom=($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)
    $codec=[System.Text.UTF8Encoding]::new($bom,$true)
    $skip=0;if($bom){$skip=3}
    return [pscustomobject]@{text=$codec.GetString($bytes,$skip,$bytes.Length-$skip);codec=$codec}
}
function Save-SettingsBeforeInstall([string]$BackupDir,[bool]$VerifiedCleanGame){
    foreach($entry in (Get-SettingsTargets)){
        if(!(Test-Path -LiteralPath $entry.path -PathType Leaf)){continue}
        $before=Hash $entry.path
        $data=Read-PreservedText $entry.path
        $token=Get-RosterToken $data.text
        $recovery=Join-Path $BackupDir ('settings-recovery-'+$entry.tag+'-'+$before+'.json')
        SaveBackup $entry.path $before $recovery
        $journal=Join-Path $BackupDir ('settings-original-'+$entry.tag+'.json')
        if(Test-Path -LiteralPath $journal -PathType Leaf){
            $rec=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($journal))
            if($rec.format -ne 1 -or $rec.tag -cne $entry.tag -or $rec.sha256 -cnotmatch '^[A-F0-9]{64}$'){throw 'Invalid original settings roster record. Keep the backups.'}
            $existing=Join-Path $BackupDir ('settings-baseline-'+$entry.tag+'-'+$rec.sha256+'.json')
            if(!(Test-Path -LiteralPath $existing -PathType Leaf) -or (Hash $existing) -cne $rec.sha256){throw 'Original saved roster backup is missing or changed. Keep the backups.'}
            if((Count-EnhancedSettingsNames (Get-RosterToken (Read-PreservedText $existing).text)) -gt 0){throw 'Original saved roster backup appears enhanced; refusing to reuse it as vanilla.'}
            Show-OK 'Existing original settings roster backup verified and retained.'
            continue
        }
        if(!$VerifiedCleanGame -or (Count-EnhancedSettingsNames $token) -gt 0){
            Show-Note 'Existing roster may already be modified; kept a recovery copy, NOT an original roster backup.'
            continue
        }
        # Never overwrite an original baseline. Only accept the exact pre-install
        # settings from a verified clean game with no detected enhanced names.
        $baseline=Join-Path $BackupDir ('settings-baseline-'+$entry.tag+'-'+$before+'.json')
        SaveBackup $entry.path $before $baseline
        $record=[pscustomobject]@{format=1;sha256=$before;tag=$entry.tag}
        $stream=[IO.File]::Open($journal,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try{
            $encoded=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $record -Compress))
            $stream.Write($encoded,0,$encoded.Length);$stream.Flush()
        }finally{$stream.Dispose()}
        Show-OK 'Pre-install saved roster backed up before installing the enhancement.'
    }
}
function Restore-SavedRoster([string]$BackupDir){
    $complete=$true
    foreach($entry in (Get-SettingsTargets)){
        if(!(Test-Path -LiteralPath $entry.path -PathType Leaf)){continue}
        $tmp=$null
        try{
            $before=Hash $entry.path;$data=Read-PreservedText $entry.path
            $current=Get-RosterToken $data.text
            $journal=Join-Path $BackupDir ('settings-original-'+$entry.tag+'.json')
            $target=$null;$hasBaseline=$false
            if(Test-Path -LiteralPath $journal -PathType Leaf){
                $record=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($journal))
                if($record.format -ne 1 -or $record.tag -cne $entry.tag -or $record.sha256 -cnotmatch '^[A-F0-9]{64}$'){throw 'Invalid original roster backup record.'}
                $backup=Join-Path $BackupDir ('settings-baseline-'+$entry.tag+'-'+$record.sha256+'.json')
                if(!(Test-Path -LiteralPath $backup -PathType Leaf) -or (Hash $backup) -cne $record.sha256){throw 'Original settings backup missing or mismatched.'}
                $target=Get-RosterToken (Read-PreservedText $backup).text
                if((Count-EnhancedSettingsNames $target) -gt 0){throw 'Original roster backup contains enhanced names; refusing to restore it as vanilla.'}
                $hasBaseline=$true
            }else{
                $detected=Count-EnhancedSettingsNames $current
                if($detected -eq 0){Show-Note 'No enhanced saved roster detected; existing settings retained.';continue}
                if($detected -le 15){
                    $complete=$false
                    Write-Warning 'Some recognized fighter names remain, but the saved roster cannot be safely identified as the mod. Use the in-game roster reset if desired.'
                    continue
                }
            }
            $updated=Set-RosterToken $data.text $current $target
            if($updated -ceq $data.text){Show-OK 'Saved roster already matches the restore target.';continue}
            # The parser must accept the candidate, and the intended exact
            # roster token must be present/absent before writing anything.
            $check=Get-RosterToken $updated
            if($null -eq $target){if($null -ne $check){throw 'Roster reset validation failed.'}}
            elseif($null -eq $check -or $check.value -cne $target.value){throw 'Roster restore validation failed.'}
            $recovery=Join-Path $BackupDir ('settings-recovery-'+$entry.tag+'-'+$before+'.json')
            SaveBackup $entry.path $before $recovery
            $tmp=$entry.path+'.tae-restore-'+[Guid]::NewGuid().ToString('N')
            [IO.File]::WriteAllText($tmp,$updated,$data.codec)
            if((Read-PreservedText $tmp).text -cne $updated){throw 'Settings preview changed.'}
            # ReplaceVerified takes the swap directory on the SAME drive.
            ReplaceVerified $tmp $entry.path $before (Hash $tmp) (Split-Path -Parent $entry.path)
            if($hasBaseline){Show-OK 'Original pre-install saved roster restored; other settings preserved.'}
            else{
                Show-OK 'Recognized enhanced roster cache cleared; recovery copy retained.'
                Show-Note 'No pre-mod settings backup existed. Let the game initialize its own defaults; use the in-game roster reset if needed.'
            }
        }catch{
            $complete=$false
            Write-Warning ('Saved roster restore incomplete: '+$_.Exception.Message)
        }finally{if($tmp -and (Test-Path -LiteralPath $tmp)){Remove-Item -LiteralPath $tmp -Force}}
    }
    return $complete
}
function Restore-MenuLabels([string]$GameRoot,[string]$BackupDir,$State){
    $complete=$true
    foreach($relative in @('loc\loc_terms.tsv','datafiles\loc\loc_terms.tsv')){
        $target=Join-Path $GameRoot $relative
        if(!(Test-Path -LiteralPath $target -PathType Leaf)){continue}
        $tmp=$null
        try{
            $before=Hash $target
            if($State -and $State.localeRelativePath -eq $relative -and $State.localeOriginalSHA256 -match '^[A-F0-9]{64}$'){
                $backup=Join-Path $BackupDir ('loc-'+$State.localeOriginalSHA256+'.tsv')
                if($before -eq $State.localeOriginalSHA256 -and (Read-PreservedText $target).text -notmatch "(?:Tae's Roster Mod|Taes Enhanced Roster|Tae's Enhanced Bruiser2D) Enabled v\d+\.\d+|Roster Mod v0\.1"){Show-OK 'Original menu localization already present.';continue}
                if($before -eq $State.localePatchedSHA256 -and (Test-Path -LiteralPath $backup -PathType Leaf) -and (Hash $backup) -eq $State.localeOriginalSHA256 -and (Read-PreservedText $backup).text -notmatch "(?:Tae's Roster Mod|Taes Enhanced Roster|Tae's Enhanced Bruiser2D) Enabled v\d+\.\d+|Roster Mod v0\.1"){
                    $tmp=$target+'.tae-restore-'+[Guid]::NewGuid().ToString('N')
                    [IO.File]::Copy($backup,$tmp,$false)
                    ReplaceVerified $tmp $target $before $State.localeOriginalSHA256 $BackupDir
                    Show-OK 'Original developer menu label restored.'
                    continue
                }
            }
            # Missing/stale state: remove ONLY this mod's exact version suffix
            # on the developer version row. Preserve all other strings.
            $data=Read-PreservedText $target
            $parts=[regex]::Split($data.text,'(\r\n|\n|\r)')
            $header=[string[]]($parts[0] -split "`t")
            $keyIndex=[Array]::IndexOf($header,'Keys')
            $suffix="(?: \| (?:Tae's Roster Mod|Taes Enhanced Roster|Tae's Enhanced Bruiser2D) Enabled v\d+\.\d+(?:\.\d+)?)+$"
            $found=0;$changed=0
            if($keyIndex -ge 0){
                for($i=2;$i -lt $parts.Count;$i+=2){
                    $cells=[string[]]($parts[$i] -split "`t")
                    if($cells.Count -le $keyIndex -or $cells[$keyIndex] -cne 'UI_Menu_Version'){continue}
                    $found++
                    for($j=0;$j -lt $cells.Count;$j++){
                        if($j -eq $keyIndex){continue}
                        $clean=[regex]::Replace($cells[$j],$suffix,'')
                        if($clean -cne $cells[$j]){$cells[$j]=$clean;$changed++}
                    }
                    $parts[$i]=$cells -join "`t"
                }
            }
            $updated=$parts -join ''
            if($updated -match '(?:Tae''s Roster Mod|Taes Enhanced Roster|Tae''s Enhanced Bruiser2D) Enabled v\d+\.\d+' -or $updated -match '(?m)(?:^|\t)Roster Mod v0\.1(?:\t|$)'){throw 'Older or unrecognized menu marker remains. Verify game files in Steam.'}
            if($changed -gt 0){
                if($found -ne 1){throw 'Ambiguous developer-version translation row.'}
                SaveBackup $target $before (Join-Path $BackupDir ('loc-recovery-'+$before+'.tsv'))
                $tmp=$target+'.tae-restore-'+[Guid]::NewGuid().ToString('N')
                [IO.File]::WriteAllText($tmp,$updated,$data.codec)
                ReplaceVerified $tmp $target $before (Hash $tmp) $BackupDir
                Show-OK 'Enhanced Roster menu suffix removed; developer version preserved.'
            }else{Show-OK 'No enhanced roster menu label found.'}
        }catch{
            $complete=$false
            Write-Warning ('Menu label restore incomplete: '+$_.Exception.Message)
        }finally{if($tmp -and (Test-Path -LiteralPath $tmp)){Remove-Item -LiteralPath $tmp -Force}}
    }
    return $complete
}
