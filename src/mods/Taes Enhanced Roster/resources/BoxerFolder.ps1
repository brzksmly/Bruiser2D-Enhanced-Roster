# Load complete, data-only fighter presets into the game's saved custom list.
# The native Edit Roster array is distinct and is not modified by this loader.
function Test-BoxerNumber($Value,[double]$Min,[double]$Max,[string]$Field,[bool]$Integer=$false){
    # Validate the underlying CLR type. Windows PowerShell 5.1 may report
    # a PSObject-decorated numeric scalar as PSCustomObject even though it
    # is a valid number. Never coerce strings, booleans, arrays or objects.
    if($null -eq $Value){throw "Invalid numeric field: $Field"}
    $code=[int][System.Type]::GetTypeCode($Value.GetType())
    if($code -lt 5 -or $code -gt 15){throw "Invalid numeric field: $Field"}
    try{$n=[double]$Value}catch{throw "Invalid numeric field: $Field"}
    if([double]::IsInfinity($n) -or [double]::IsNaN($n) -or $n -lt $Min -or $n -gt $Max -or ($Integer -and $n -ne [math]::Floor($n))){throw "Out-of-range field: $Field"}
}
# The game's ladders have places 0 to 60. A higher rank stops the game when Career opens after Quick Play.
$script:ModLastRank=60
function Limit-BoxerRank($Row){
    foreach($key in @('ranking','rankingBK')){if($Row.$key -gt $script:ModLastRank){$Row.$key=$script:ModLastRank}}
}
function Assert-BoxerPreset($Row,$Template){
    if($null -eq $Row -or $Row -isnot [PSCustomObject]){throw 'Each preset must be a complete fighter JSON object.'}
    $keys=@($Row.PSObject.Properties.Name)
    $required=@($Template.PSObject.Properties.Name | Where-Object {$_ -cnotin @('hotHeadedScore','customID')})
    foreach($key in $required){if($keys -cnotcontains $key){throw "Missing fighter field: $key"}}
    foreach($key in $keys){if($key -cnotin $required -and $key -cnotin @('hotHeadedScore','customID')){throw "Unrecognized fighter field: $key"}}
    if($Row.nameID -isnot [string] -or [string]::IsNullOrWhiteSpace($Row.nameID) -or $Row.nameID.Length -gt 80 -or $Row.nameID -cne $Row.nameID.Trim() -or $Row.nameID -match '[\x00-\x1F\x7F]'){throw 'Invalid fighter nameID.'}
    # These are conservative bounds based on the supported roster schema.
    # The launcher does not invent additional game appearance preset IDs.
    $integerLimits=@{
        flagStyle=@(0,23);bootsCol=@(0,20);lacesCol=@(0,17);patternStyle=@(0,1);patternCol=@(0,18);
        boxingStyle=@(0,2);tattooStyle=@(0,0);secondaryCol=@(0,0);faceStyle=@(0,4);hairStyle=@(0,7);hairCol=@(0,4);
        scarTissue=@(0,0);skinCol=@(0,5);patternMod=@(0,0);hemCol=@(-1,-1);tattooCol=@(-1,-1);pigment=@(1,1);
        fat=@(0,1);nameSoundFirst=@(-1,-1);nameSoundMiddle=@(-1,-1);nameSoundLast=@(-1,-1);
        shortsCol=@(0,20);glovesCol=@(0,14);wrapsCol=@(0,16);waistbandCol=@(0,20);
        level=@(1,1);age=@(17,17);wins=@(0,10000);losses=@(0,10000);draws=@(0,10000);
        ranking=@(0,199);rankingBK=@(0,199);charisma=@(0,10);temper=@(0,10);composure=@(0,10);
        ego=@(0,10);professionalism=@(0,10);fightsCount=@(0,30000);iqLo=@(0,40);iqHi=@(0,40);mobAffiliated=@(0,8)
    }
    foreach($key in $integerLimits.Keys){$lim=$integerLimits[$key];Test-BoxerNumber $Row.$key $lim[0] $lim[1] $key $true}
    # The original preset data uses fractional Boxing IQ values.
    Test-BoxerNumber $Row.boxingIQ 0 25 'boxingIQ'
    Test-BoxerNumber $Row.height -0.04 0.15 'height'
    Test-BoxerNumber $Row.weight 200 200 'weight'
    Test-BoxerNumber $Row.purse 0 1000000000 'purse'
    if($keys -ccontains 'hotHeadedScore'){Test-BoxerNumber $Row.hotHeadedScore 0 100 'hotHeadedScore'}
    foreach($key in @('earlyKO','onPeds')){if($Row.$key -isnot [bool]){throw "Invalid boolean: $key"}}
    if($Row.skill -isnot [array] -or $Row.skill.Length -ne 6){throw 'skill must contain six numeric stats.'}
    foreach($v in $Row.skill){Test-BoxerNumber $v 0 25 'skill'}
    if($Row.belt -isnot [array] -or $Row.belt.Length -ne 4){throw 'belt must contain four entries.'}
    foreach($v in $Row.belt){Test-BoxerNumber $v -1 3 'belt' $true}
    if($Row.contraband -isnot [array] -or $Row.contraband.Length -ne 4){throw 'contraband must contain four booleans.'}
    foreach($v in $Row.contraband){if($v -isnot [bool]){throw 'Invalid contraband field.'}}
    if($Row.vitals -isnot [array] -or $Row.vitals.Length -ne 7){throw 'vitals must contain seven pairs.'}
    foreach($pair in $Row.vitals){
        if($pair -isnot [array] -or $pair.Length -ne 2){throw 'Invalid vitals pair.'}
        foreach($v in $pair){Test-BoxerNumber $v 0 100 'vitals'}
    }
}
function Get-BoxerFolderProfiles([string]$Folder){
    if(!(Test-Path -LiteralPath $Folder -PathType Container)){throw 'CustomBoxers folder missing; extract the full release.'}
    $reference=@(ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Tae_Real_Boxers_60.json'))))
    if($reference.Count -eq 1 -and $reference[0] -is [array]){$reference=@($reference[0])}
    $template=$reference[2]
    $names=@{};$entries=@()
    foreach($file in @(Get-ChildItem -LiteralPath $Folder -File -Filter '*.json' | Sort-Object Name)){
        if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw "$($file.Name): linked JSON files are unsupported. Copy the actual file into CustomBoxers."}
        try{
            if($file.Length -gt 2000000){throw 'Preset file exceeds the 2 MB safety limit.'}
            $rows=@(ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file.FullName)))
            if($rows.Count -eq 1 -and $rows[0] -is [array]){$rows=@($rows[0])}
            if($rows.Count -eq 0){throw 'Empty fighter file.'}
            foreach($row in $rows){
                Assert-BoxerPreset $row $template
                Limit-BoxerRank $row
                $name=[string]$row.nameID
                $canonical=ConvertTo-Json -InputObject $row -Compress -Depth 100
                if($names.ContainsKey($name)){
                    if($names[$name].json -ceq $canonical){
                        Show-Note "Identical duplicate profile skipped: $($file.Name) (same data as $($names[$name].file))."
                        continue
                    }
                    throw "Conflicting duplicate fighter files: $($names[$name].file) and $($file.Name). Keep only one version."
                }
                $names[$name]=[pscustomobject]@{json=$canonical;file=$file.Name}
                $entries+=[pscustomobject]@{row=$row;file=$file.Name}
                if($entries.Count -gt 200){throw 'Folder exceeds the 200-fighter launcher safety limit.'}
            }
        }catch{throw "$($file.Name): $($_.Exception.Message)"}
    }
    return $entries
}
function Install-BoxerFolder([string]$GameRoot,[string]$BackupDir,[string]$LoadReceiptPath,[switch]$SyncManaged,[string[]]$OnlyNames=@()){
    Show-Page 'Load CustomBoxers Folder'
    $folder=Join-Path (Join-Path $GameRoot 'mods\Taes Enhanced Roster') 'CustomBoxers'
    $profiles=@(Get-BoxerFolderProfiles $folder)
    if($OnlyNames.Count -gt 0){$profiles=@($profiles | Where-Object {$OnlyNames -contains [string]$_.row.nameID})}
    Set-ModPackProfileLook $GameRoot $profiles
    Show-Note "$($profiles.Count) validated fighter profile(s) in CustomBoxers."
    $options=@()
    foreach($entry in (Get-SettingsTargets)){
        if(!(Test-Path -LiteralPath $entry.path -PathType Leaf)){continue}
        $before=Hash $entry.path;$data=Read-PreservedText $entry.path
        $settings=ConvertFrom-Json -InputObject $data.text
        $keys=@($settings.PSObject.Properties.Name)
        if($keys -cnotcontains 'version_id' -or $keys -cnotcontains 'difficulty' -or $keys -cnotcontains 'fullscreen'){continue}
        $token=Get-RosterToken $data.text
        $options+=[pscustomobject]@{entry=$entry;hash=$before;data=$data;token=$token}
    }
    if($options.Count -eq 0){Show-Note 'No game-created settings file found yet.';return 'NotReady'}
    $chosen=$options[0]
    if($options.Count -gt 1){
        $allowed=@('0')
        for($i=0;$i -lt $options.Count;$i++){$key=[string]($i+1);$allowed+=$key;Show-Option $key $options[$i].entry.path}
        Show-Option '0' 'Skip'
        $choice=Read-Choice 'Choose your active game settings (Enter = skip)' $allowed '0'
        if($choice -eq '0'){return 'Skipped'}
        $chosen=$options[([int]$choice)-1]
    }
    $original=$chosen.token;$base=$original
    if($null -eq $base -or $base.rows.Count -eq 0){
        $seed=Get-DefaultCustomRosterSeed
        $initialized=Set-RosterToken $chosen.data.text $original $seed
        $base=Get-RosterToken $initialized
        Show-Note 'Initializes the included 60-fighter lineup because the saved custom roster is empty.'
    }
    $protected=Get-FolderBaseNames
    $ownership=Get-FolderOwnership $BackupDir $chosen.entry.tag
    $baselineIds=Get-ProtectedBaselineIds $BackupDir $chosen.entry.tag
    $plan=Get-FolderSyncPlan $base $profiles $ownership $protected $baselineIds ([bool]$SyncManaged)
    $removed=@($plan.remove)
    foreach($row in $plan.adopt){Add-FolderOwnership $ownership $row}
    $base=Remove-FolderSlots $base $removed
    $tuned=0
    if($SyncManaged){
        $tuning=Update-ManagedBoxerTuning $base $profiles $ownership $protected $baselineIds
        $base=$tuning.base
        $tuned=$tuning.count
    }
    $seen=@{};$ids=@{}
    foreach($row in $base.rows){
        if($row.nameID){$seen[[string]$row.nameID]=$true}
        if($row.customID){$ids[[string]$row.customID]=$true}
    }
    foreach($oldId in $ownership.ids.Keys){$ids[$oldId]=$true}
    $added=@();$newRows=@();$skipped=0
    foreach($entry in $profiles){
        $name=[string]$entry.row.nameID
        # Mystery test profiles deliberately keep the reveal inside the game.
        $display=$name
        if($entry.file -ieq 'Surprise_Boxer.json'){$display='Mystery fighter (identity hidden)'}
        if($seen.ContainsKey($name)){Show-Note "Already present: $display (no duplicate added).";$skipped++;continue}
        if($base.rows.Count+$added.Count -ge 200){throw 'Custom roster exceeds the 200-fighter launcher safety limit; no changes written.'}
        $row=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $entry.row -Compress -Depth 100)
        if($row.PSObject.Properties.Name -ccontains 'customID'){$row.PSObject.Properties.Remove('customID')}
        do{$id=(Get-Date).ToString('yyyy-MM-dd-H-m-s')+'-'+(Get-Random -Minimum 100000 -Maximum 1000000)}while($ids.ContainsKey($id))
        $row | Add-Member -NotePropertyName 'customID' -NotePropertyValue $id
        $ids[$id]=$true;$seen[$name]=$true
        $json=ConvertTo-Json -InputObject $row -Compress -Depth 100
        $newRows+=$json;$added+=$row
        if(!$protected.ContainsKey($name)){Add-FolderOwnership $ownership $row}
        Show-Note "Add: $display ($($entry.file))"
    }
    if($added.Count -eq 0 -and $removed.Count -eq 0 -and $tuned -eq 0 -and $null -ne $original -and $original.rows.Count -ne 0){
        Show-OK "No new fighters needed; $($base.rows.Count) saved custom fighters. $skipped existing profile(s) preserved."
        Assert-CustomGameClosed $GameRoot
        if((Hash $chosen.entry.path) -ne $chosen.hash){throw 'Settings changed before ownership verification. Retry with Bruisers closed.'}
        Save-FolderOwnership $ownership $GameRoot $BackupDir
        Write-FolderLoadReceipt $LoadReceiptPath $BackupDir $chosen.entry.path @($base.rows)
        return 'Installed'
    }
    $value=$base.value
    if($newRows.Count -gt 0){
        $value=$value.Substring(0,$value.Length-1)+','+($newRows -join ',')+']'
    }
    $updated=Set-RosterToken $chosen.data.text $original ([pscustomobject]@{value=$value})
    $verified=Get-RosterToken $updated
    $expected=@($base.rows)+@($added)
    if($verified.rows.Count -ne $expected.Count){throw 'Custom boxer count failed verification.'}
    for($i=0;$i -lt $expected.Count;$i++){
        if((ConvertTo-Json -InputObject $verified.rows[$i] -Compress -Depth 100) -cne (ConvertTo-Json -InputObject $expected[$i] -Compress -Depth 100)){
            throw "Custom boxer verification failed at slot $i."
        }
    }
    $target=$chosen.entry.path;$before=$chosen.hash
    Assert-CustomGameClosed $GameRoot
    if((Hash $target) -ne $before){throw 'Settings changed. Use the regular load-and-restart option.'}
    $recovery=Join-Path $BackupDir ('settings-recovery-'+$chosen.entry.tag+'-'+$before+'.json')
    SaveBackup $target $before $recovery
    $tmp=$target+'.tae-boxer-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::WriteAllText($tmp,$updated,$chosen.data.codec)
        if((Read-PreservedText $tmp).text -cne $updated){throw 'Custom roster preview failed verification.'}
        Assert-CustomGameClosed $GameRoot
        ReplaceVerified $tmp $target $before (Hash $tmp) (Split-Path -Parent $target)
        Show-OK "$($added.Count) new folder fighter(s) loaded; $($removed.Count) not in the folder deleted; $tuned folder fighter(s) tuned. $($verified.rows.Count) total saved custom fighters."
        Show-OK 'All other roster slots and unrelated settings retained; pre-change settings backed up.'
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
    Save-FolderOwnership $ownership $GameRoot $BackupDir
    Write-FolderLoadReceipt $LoadReceiptPath $BackupDir $target $expected
    Show-Note 'Launch Bruisers; choose Custom in Quick Play. Edit Roster uses a separate native roster list.'
    return 'Installed'
}
function Start-BoxerFolderSetup([string]$GameRoot,[string]$BackupDir,[string]$LoadReceiptPath,[switch]$SyncManaged,[string[]]$OnlyNames=@()){
    while($true){
        try{
            $result=Install-BoxerFolder $GameRoot $BackupDir $LoadReceiptPath -SyncManaged:$SyncManaged -OnlyNames $OnlyNames
            if($result -eq 'Installed'){return $true}
            if($result -eq 'Skipped'){return $false}
            Show-Note 'First launch is needed so Bruisers can create its own settings.'
            Show-Option '1' 'Start Bruisers Through Steam'
            Show-Option '2' 'Check Settings Again (If Already Initialized)'
            Show-Option '0' 'Skip Folder Loading'
            $retry=Read-Choice 'Choose 1, 2 or 0 (Enter = 1)' @('1','2','0') '1'
            if($retry -eq '0'){return $false}
            if($retry -eq '1'){
                $started=Start-Bruisers $GameRoot
                if(!$started){Show-Note 'If needed, launch Bruisers from Steam manually.'}
                Show-Note 'Wait until the game reaches its MAIN MENU. Back out to the main menu after visiting Edit Roster if needed.'
                $ready=Read-Choice 'Game has initialized settings and is ready to close? (Y/N, Enter = N)' @('Y','N') 'N'
                if($ready -ne 'Y'){return $false}
            }
            if(!(Close-Bruisers $GameRoot)){return $false}
        }catch{
            Write-ModWarning ('CustomBoxers load stopped before completing: '+$_.Exception.Message)
            Show-Note 'Fix invalid preset files or close the game before trying again. The game binary was not changed by this step.'
            $retry=Read-Choice 'Retry loading CustomBoxers? (Y/N, Enter = N)' @('Y','N') 'N'
            if($retry -ne 'Y'){return $false}
        }
    }
}
