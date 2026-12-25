# Seed Kimbo into the game's persisted default custom roster. Existing
# rosters retain all but the approved one-slot replacement. No base fighter
# or career save is changed. Only an empty/uninitialized custom list gets
# the full bundled 60 presets.
function Get-CustomKimboCandidate($Token) {
    if($null -eq $Token -or $Token.rows.Count -eq 0){return $null}
    $rows=@($Token.rows)
    if(@($rows | Where-Object {[string]$_.nameID -ieq 'Kimbo Slice'}).Count -gt 0){
        return [pscustomobject]@{existing=$true;index=-1;name='Kimbo Slice';reason='Already present'}
    }
    # Only consider known boxer identities, including the original aliases
    # that the game may have cached before its name patch. The caller has
    # already verified the enhanced game installation.
    $profiles=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'career-identities.json')))
    $alias=@{}
    foreach($row in $profiles.profiles){
        foreach($name in (@([string]$row.name)+@($row.aliases))){if($name){$alias[[string]$name]=[string]$row.name}}
    }
    $recognized=0
    foreach($fighter in $rows){if($alias.ContainsKey([string]$fighter.nameID)){$recognized++}}
    if($recognized -le 15){return $null}
    $counts=@{};$eligible=@()
    for($i=0;$i -lt $rows.Count;$i++){
        $f=$rows[$i];$name=[string]$f.nameID
        if(!$alias.ContainsKey($name)){continue}
        $canonical=$alias[$name]
        if(!$counts.ContainsKey($canonical)){$counts[$canonical]=0};$counts[$canonical]++
        if($f.skill -isnot [array] -or $f.skill.Length -ne 6){continue}
        $total=0.0;$valid=$true
        foreach($n in $f.skill){
            try{$x=[double]$n}catch{$valid=$false;break}
            if($null -eq $n -or $n -is [string] -or $n -is [bool] -or [double]::IsNaN($x) -or [double]::IsInfinity($x) -or $x -lt 0 -or $x -gt 25){$valid=$false;break}
            $total+=$x
        }
        if(!$valid){continue}
        $eligible+=[pscustomobject]@{existing=$false;index=$i;name=$name;canonical=$canonical;total=$total;reason='Known custom fighter also present in the base roster'}
    }
    # Prefer the weakest of repeated identities. Keep the strongest version.
    $dupes=@()
    foreach($candidate in $eligible){
        if($counts[$candidate.canonical] -gt 1){
            $peers=@($eligible | Where-Object {$_.canonical -eq $candidate.canonical})
            if($peers.Count -gt 1){
                $weak=@($peers | Sort-Object -Property total,index)[0]
                if($candidate.index -eq $weak.index){$candidate.reason='Weaker duplicate; another version remains';$dupes+=$candidate}
            }
        }
    }
    if($dupes.Count -gt 0){return @($dupes | Sort-Object -Property total,index)[0]}
    # Standard shipped 60: Zhang is the lowest-rated slot; still available in
    # the developer/base roster and in the separate career profiles.
    $zhang=@($eligible | Where-Object {$_.canonical -eq 'Zhang Zhilei'})
    if($zhang.Count -gt 0){$zhang[0].reason='Lowest-rated fighter in the shipped 60-preset roster; base boxer retained';return $zhang[0]}
    # Otherwise only use a known mod identity that also has a base-name entry.
    $base=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'roster-names.json')))
    $baseNames=@{}
    foreach($row in $base){foreach($n in @($row.gameName,$row.fullName)){if($alias.ContainsKey([string]$n)){$baseNames[$alias[[string]$n]]=$true}}}
    $fallback=@($eligible | Where-Object {$baseNames.ContainsKey($_.canonical)} | Sort-Object -Property total,index)
    if($fallback.Count -gt 0){return $fallback[0]}
    return $null
}
function Get-KimboReplacement($Original,$FighterPatch){
    # Copy only the approved profile fields onto this slot, retaining its
    # original schema, ID, ranking, weight/age conventions and other fields.
    $copy=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Original -Depth 100 -Compress)
    foreach($prop in $FighterPatch.PSObject.Properties){
        if($copy.PSObject.Properties.Name -cnotcontains $prop.Name){throw "Unsupported custom fighter schema: $($prop.Name) missing."}
        $copy.($prop.Name)=$prop.Value
    }
    foreach($prop in $Original.PSObject.Properties){
        if($FighterPatch.PSObject.Properties.Name -cnotcontains $prop.Name){
            if((ConvertTo-Json -InputObject $copy.($prop.Name) -Depth 100 -Compress) -cne (ConvertTo-Json -InputObject $prop.Value -Depth 100 -Compress)){throw "Unapproved custom fighter field changed: $($prop.Name)"}
        }
    }
    return $copy
}
function Assert-CustomGameClosed([string]$GameRoot){
    if(Get-Command Get-BruisersProcesses -ErrorAction SilentlyContinue){
        if(@(Get-BruisersProcesses $GameRoot).Count -gt 0){throw 'Close Bruisers completely before modifying saved rosters.'}
    }
    $exes=@(Get-ChildItem -LiteralPath $GameRoot -Filter '*.exe' -File | ForEach-Object {$_.FullName})
    foreach($proc in (Get-Process -ErrorAction SilentlyContinue)){
        $p=$null;try{$p=$proc.Path}catch{}
        if($p -and $exes -contains $p){throw 'Close Bruisers completely before modifying the saved roster.'}
    }
}
function Get-DefaultCustomRosterSeed {
    # The shipped array is the user's compatible 60-fighter export, not a
    # fabricated settings file. Create only game-format custom slot IDs.
    # Build the raw JSON array from original row tokens so Windows PowerShell
    # 5.1 cannot wrap skill arrays or alter any other fighter field.
    $raw=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Tae_Real_Boxers_60.json'))
    $presetRows=@(ConvertFrom-Json -InputObject $raw)
    if($presetRows.Count -eq 1 -and $presetRows[0] -is [array]){$presetRows=@($presetRows[0])}
    $objects=[regex]::Matches($raw,'\{(?:[^{}"\\]|"(?:[^"\\]|\\.)*")*\}')
    if($presetRows.Count -ne 60 -or $objects.Count -ne 60){throw 'Default custom roster preset has an unsupported layout.'}
    $names=@{};$seedRows=@()
    $stamp=(Get-Date).ToString('yyyy-MM-dd-H-m-s')
    $startId=Get-Random -Minimum 100000 -Maximum 999940
    for($i=0;$i -lt $presetRows.Count;$i++){
        $row=$presetRows[$i];$name=[string]$row.nameID
        if([string]::IsNullOrWhiteSpace($name) -or $names.ContainsKey($name) -or $row.PSObject.Properties.Name -contains 'customID'){throw 'Invalid or duplicate default preset fighter.'}
        if($row.skill -isnot [array] -or $row.skill.Length -ne 6){throw 'Invalid default preset skills.'}
        foreach($skill in $row.skill){if($skill -is [string] -or $skill -is [bool] -or $null -eq $skill -or [double]$skill -lt 0 -or [double]$skill -gt 25){throw 'Invalid preset skill value.'}}
        $names[$name]=$true
        $id=$stamp+'-'+($startId+$i)
        $seedRows+=('{"customID":'+(ConvertTo-Json -InputObject $id -Compress)+','+$objects[$i].Value.Substring(1))
    }
    if(!$names.ContainsKey('Kimbo Slice')){throw 'Kimbo is missing from the bundled default preset.'}
    return [pscustomobject]@{value=('['+($seedRows -join ',')+']');presetRows=$presetRows}
}
function Install-SeededCustomRoster($Chosen,[string]$GameRoot,[string]$BackupDir){
    $target=$Chosen.entry.path
    $before=$Chosen.hash
    $seed=Get-DefaultCustomRosterSeed
    # This is only called when the game's own valid settings file exists but
    # customFighters is absent or empty; never overwrite a populated roster.
    if($null -ne $Chosen.token -and $Chosen.token.rows.Count -ne 0){throw 'Custom roster is no longer empty.'}
    $updated=Set-RosterToken $Chosen.data.text $Chosen.token $seed
    $verified=Get-RosterToken $updated
    if($null -eq $verified -or $verified.rows.Count -ne 60){throw 'Default roster seed did not verify.'}
    $ids=@{}
    for($i=0;$i -lt 60;$i++){
        $actual=$verified.rows[$i];$expected=$seed.presetRows[$i]
        if([string]::IsNullOrWhiteSpace([string]$actual.customID) -or $ids.ContainsKey([string]$actual.customID)){throw 'Duplicate or missing custom slot ID.'}
        $ids[[string]$actual.customID]=$true
        foreach($prop in $expected.PSObject.Properties){
            if((ConvertTo-Json -InputObject $actual.($prop.Name) -Depth 100 -Compress) -cne (ConvertTo-Json -InputObject $prop.Value -Depth 100 -Compress)){throw "Default fighter field changed: $($prop.Name)"}
        }
        if(@($actual.PSObject.Properties).Count -ne (@($expected.PSObject.Properties).Count+1)){throw 'Unexpected default fighter schema.'}
    }
    $kimbo=@($verified.rows | Where-Object {[string]$_.nameID -ceq 'Kimbo Slice'})
    if($kimbo.Count -ne 1 -or $kimbo[0].wins -ne 7 -or $kimbo[0].losses -ne 0){throw 'Kimbo default roster verification failed.'}
    Assert-CustomGameClosed $GameRoot
    if((Hash $target) -ne $before){throw 'Settings changed while initializing the roster. Close the game and retry.'}
    $recovery=Join-Path $BackupDir ('settings-recovery-'+$Chosen.entry.tag+'-'+$before+'.json')
    SaveBackup $target $before $recovery
    $tmp=$target+'.tae-default-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::WriteAllText($tmp,$updated,$Chosen.data.codec)
        if((Read-PreservedText $tmp).text -cne $updated){throw 'Saved roster preview failed verification.'}
        Assert-CustomGameClosed $GameRoot
        ReplaceVerified $tmp $target $before (Hash $tmp) (Split-Path -Parent $target)
        Show-OK 'Default saved custom roster initialized: 60 fighters including Kimbo Slice.'
        Show-OK 'Original settings backed up; no other settings changed. No import required.'
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
    $script:KimboSetupStatus='Installed'
    return $true
}
function Install-KimboCustomSlot([string]$GameRoot,[string]$BackupDir){
    $script:KimboSetupStatus='NotReady'
    Show-Page 'Enhanced Custom Roster'
    $options=@()
    foreach($entry in (Get-SettingsTargets)){
        if(!(Test-Path -LiteralPath $entry.path -PathType Leaf)){continue}
        $before=Hash $entry.path;$data=Read-PreservedText $entry.path
        $token=Get-RosterToken $data.text
        $candidate=Get-CustomKimboCandidate $token
        $seed=$false
        if($null -eq $token -or $token.rows.Count -eq 0){
            $settings=ConvertFrom-Json -InputObject $data.text
            # Only seed an actual game-initialized settings document, not
            # arbitrary JSON or a fabricated settings file.
            $keys=$settings.PSObject.Properties.Name
            if($keys -contains 'version_id' -and $keys -contains 'difficulty' -and $keys -contains 'fullscreen'){
                $seed=$true
            }
        }
        if($seed -or $null -ne $candidate){$options+=[pscustomobject]@{entry=$entry;candidate=$candidate;hash=$before;data=$data;token=$token;seed=$seed}}
    }
    if($options.Count -eq 0){
        Show-Note 'No compatible saved custom roster yet. Setup can wait while Bruisers initializes it.'
        Show-Note 'Once the game creates settings, setup can seed an empty custom roster automatically; no JSON import is required.'
        return $false
    }
    $chosen=$options[0]
    if($options.Count -gt 1){
        $allowed=@('0')
        for($i=0;$i -lt $options.Count;$i++){
            $key=[string]($i+1);$allowed+=$key
            Show-Option $key $options[$i].entry.path
        }
        Show-Option '0' 'Skip'
        $choice=Read-Choice 'Choose your active saved roster (Enter = skip)' $allowed '0'
        if($choice -eq '0'){$script:KimboSetupStatus='Skipped';return $false}
        $chosen=$options[([int]$choice)-1]
    }
    if($chosen.seed){return (Install-SeededCustomRoster $chosen $GameRoot $BackupDir)}
    $target=$chosen.entry.path;$candidate=$chosen.candidate;$raw=$chosen.data.text;$token=$chosen.token;$before=$chosen.hash
    if($candidate.existing){$script:KimboSetupStatus='Installed';Show-OK 'Kimbo Slice already exists in this custom roster. No duplicate installed.';return $true}
    $profile=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'kimbo-slice-profile.json')))
    $index=[int]$candidate.index
    $original=$token.rows[$index]
    $newFighter=Get-KimboReplacement $original $profile
    # Current supported custom fighter rows are flat objects containing JSON
    # scalars and nested arrays. Refuse an unknown nested-object layout.
    $objects=[regex]::Matches($token.value,'\{(?:[^{}"\\]|"(?:[^"\\]|\\.)*")*\}')
    if($objects.Count -ne $token.rows.Count){throw 'Custom roster layout not safely recognized. No settings changed.'}
    $span=$objects[$index]
    $parsed=ConvertFrom-Json -InputObject $span.Value
    if((ConvertTo-Json -InputObject $parsed -Depth 100 -Compress) -cne (ConvertTo-Json -InputObject $original -Depth 100 -Compress)){throw 'Custom slot token mismatch.'}
    $json=ConvertTo-Json -InputObject $newFighter -Depth 100 -Compress
    $start=$token.start+$span.Index
    $updated=$raw.Substring(0,$start)+$json+$raw.Substring($start+$span.Length)
    $verified=Get-RosterToken $updated
    if($verified.rows.Count -ne $token.rows.Count){throw 'Unexpected roster size change.'}
    for($i=0;$i -lt $token.rows.Count;$i++){
        $expected=$token.rows[$i];if($i -eq $index){$expected=$newFighter}
        if((ConvertTo-Json -InputObject $verified.rows[$i] -Depth 100 -Compress) -cne (ConvertTo-Json -InputObject $expected -Depth 100 -Compress)){throw "Unexpected custom fighter change at slot $i."}
    }
    $new=$verified.rows[$index]
    if([string]$new.nameID -cne 'Kimbo Slice' -or $new.skill -isnot [array] -or $new.skill.Length -ne 6 -or $new.wins -ne 7 -or $new.losses -ne 0){throw 'Kimbo profile validation failed.'}
    if($original.PSObject.Properties.Name -contains 'customID' -and $new.customID -cne $original.customID){throw 'Custom slot ID changed.'}
    Show-Note ("Replace "+$candidate.name+" (skill total "+$candidate.total+") with Kimbo Slice (86 total).")
    Show-Note $candidate.reason
    Show-Note '7 wins / 0 losses (6 KOs in real boxing); heavy punching power, lower speed and endurance. Appearance uses existing game presets.'
    Show-Note 'Only this custom slot changes; all other fighters and settings stay unchanged. The original settings file is backed up.'
    # The main Install Enhanced Roster confirmation covers this one-slot
    # replacement. Do not require a second fighter-specific installer.
    Assert-CustomGameClosed $GameRoot
    if((Hash $target) -ne $before){throw 'Settings changed during preview. Close the game and retry.'}
    $backup=Join-Path $BackupDir ('settings-recovery-'+$chosen.entry.tag+'-'+$before+'.json')
    SaveBackup $target $before $backup
    $tmp=$target+'.tae-kimbo-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::WriteAllText($tmp,$updated,$chosen.data.codec)
        if((Read-PreservedText $tmp).text -cne $updated){throw 'Kimbo settings preview verification failed.'}
        Assert-CustomGameClosed $GameRoot
        ReplaceVerified $tmp $target $before (Hash $tmp) (Split-Path -Parent $target)
        Show-OK ("Kimbo Slice installed. "+$verified.rows.Count+" custom fighters; other slots unchanged.")
        Show-OK 'Original custom roster backed up. Launch Bruisers and check Edit Roster.'
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
    $script:KimboSetupStatus='Installed'
    return $true
}
function Start-KimboSetup([string]$GameRoot,[string]$BackupDir){
    while($true){
        try{
            if(Install-KimboCustomSlot $GameRoot $BackupDir){return}
            if($script:KimboSetupStatus -eq 'Skipped'){return}
            Show-Page 'Finish Initializing The Custom Roster'
            Show-Note '1. Leave this installer window open and launch Bruisers.'
            Show-Note '2. Open Options > Edit Roster so the game creates its custom roster.'
            Show-Note '3. Back out to the MAIN MENU and close Bruisers completely.'
            Show-Note '4. Return here and press Enter to finish the integrated custom roster update.'
            Show-Option '1' 'Check The Saved Roster Again'
            Show-Option '0' 'Finish Without Changing The Saved Custom Roster'
            $retry=Read-Choice 'Choose 1 or 0 (Enter = 1)' @('1','0') '1'
            if($retry -eq '0'){Show-Note 'Saved custom roster initialization skipped. Run regular setup again when game settings are available.';return}
        }catch{
            Write-Warning ('Custom roster integration could not finish: '+$_.Exception.Message)
            Show-Note 'Game roster installation is unaffected. Close Bruisers before retrying the integrated roster step.'
            $retry=Read-Choice 'Retry this integrated roster step? (Y/N, Enter = N)' @('Y','N') 'N'
            if($retry -ne 'Y'){return}
        }
    }
}
