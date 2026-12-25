# Shared creator data and closed-game tuning. No GUI or game writes at import.
function Get-CreatorTemplate {
    return (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'creator-template.json'))))
}
function Copy-CreatorRow($Row){
    return (ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Row -Depth 100 -Compress))
}
# These fields are all validated by the existing complete-profile validator.
# Guide labels are separate from stored numeric game values.
function Get-CreatorFields {
    [ordered]@{
        boxingIQ=@('Boxing IQ',0,25,2,'Skills')
        iqLo=@('IQ lower bound',0,40,0,'Skills')
        iqHi=@('IQ upper bound',0,40,0,'Skills')
        boxingStyle=@('Boxing style',0,2,0,'Skills')
        charisma=@('Charisma',0,10,0,'Personality')
        temper=@('Temper',0,10,0,'Personality')
        composure=@('Composure',0,10,0,'Personality')
        ego=@('Ego',0,10,0,'Personality')
        professionalism=@('Professionalism',0,10,0,'Personality')
        skinCol=@('Skin tone',0,5,0,'Appearance')
        faceStyle=@('Face details',0,4,0,'Appearance')
        hairStyle=@('Hairstyle',0,7,0,'Appearance')
        hairCol=@('Hair color',0,4,0,'Appearance')
        height=@('Height modifier',-0.04,0.15,3,'Appearance')
        fat=@('Body build',0,1,0,'Appearance')
        flagStyle=@('Flag',0,23,0,'Appearance')
        shortsCol=@('Shorts color',0,20,0,'Gear')
        waistbandCol=@('Waistband color',0,20,0,'Gear')
        glovesCol=@('Gloves color',0,14,0,'Gear')
        wrapsCol=@('Wraps color',0,16,0,'Gear')
        bootsCol=@('Boots color',0,20,0,'Gear')
        lacesCol=@('Laces color',0,17,0,'Gear')
        patternStyle=@('Shorts pattern',0,1,0,'Gear')
        patternCol=@('Pattern color',0,18,0,'Gear')
    }
}
function Get-CreatorGuide {
    $guide=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'creator-guide.json')))
    if(@($guide.skills).Count -ne 6){throw 'Creator guide must contain six skills.'}
    $fields=Get-CreatorFields
    foreach($property in $guide.choices.PSObject.Properties){
        $key=$property.Name
        if(!$fields.Contains($key)){throw "Unknown creator guide field: $key"}
        $spec=$fields[$key];$entries=@($property.Value)
        if($entries.Count -ne ($spec[2]-$spec[1]+1)){throw "Incomplete choices for $key"}
        for($i=0;$i -lt $entries.Count;$i++){
            $entry=$entries[$i]
            if([int]$entry.id -ne ($spec[1]+$i) -or [string]::IsNullOrWhiteSpace([string]$entry.label)){throw "Invalid creator choice: $key"}
            if($entry.PSObject.Properties.Name -contains 'rgb' -and [string]$entry.rgb -notmatch '^#[0-9A-Fa-f]{6}$'){throw "Invalid creator color: $key"}
        }
    }
    return $guide
}
function Get-CreatorEditableKeys {
    'skill'
    foreach($key in (Get-CreatorFields).Keys){[string]$key}
    'earlyKO'
}
function Get-CreatorFileHash([string]$Path){
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}
function Get-CreatorInventory([string]$Folder){
    $template=Get-CreatorTemplate
    $total=0
    foreach($file in @(Get-ChildItem -LiteralPath $Folder -File -Filter '*.json' | Sort-Object Name)){
        if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw "$($file.Name): linked JSON files are unsupported. Copy the actual file into CustomBoxers."}
        if($file.Length -gt 2000000){throw "$($file.Name): preset exceeds 2 MB."}
        $hash=Get-CreatorFileHash $file.FullName
        $raw=[IO.File]::ReadAllText($file.FullName)
        $rows=@(ConvertFrom-Json -InputObject $raw)
        if($rows.Count -eq 1 -and $rows[0] -is [array]){$rows=@($rows[0])}
        if($rows.Count -eq 0){throw "$($file.Name): empty fighter file."}
        for($i=0;$i -lt $rows.Count;$i++){
            try{Assert-BoxerPreset $rows[$i] $template}catch{throw "$($file.Name): $($_.Exception.Message)"}
            $total++
            # Keep the original index and hash so editing arrays changes just one row.
            [pscustomobject]@{row=$rows[$i];path=$file.FullName;file=$file.Name;index=$i;hash=$hash;isArray=($raw.TrimStart().StartsWith('['));rows=$rows}
        }
        if((Get-CreatorFileHash $file.FullName) -cne $hash){throw "$($file.Name) changed while reading. Refresh the list."}
        if($total -gt 200){throw 'More than 200 profiles in the folder. Reduce the folder before editing.'}
    }
}
function Get-CreatorFilenameStem([string]$Name){
    # Preserve letters and numbers (including Unicode), underscores and hyphens.
    # Replace every run of spaces/punctuation with a single underscore.
    $stem=([regex]::Replace($Name.Trim(),'[^\p{L}\p{Nd}_-]+','_')).Trim([char[]]'_-')
    if([string]::IsNullOrWhiteSpace($stem)){throw 'Choose a fighter name containing letters or numbers.'}
    if($stem -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$'){throw 'That fighter name is reserved as a Windows filename. Choose another name.'}
    return $stem
}
function Save-CreatorProfile([string]$Folder,[string]$BackupDir,$Row,$Editing,$Protected){
    $template=Get-CreatorTemplate
    Assert-BoxerPreset $Row $template
    if($Row.iqLo -gt $Row.iqHi){throw 'IQ lower bound cannot exceed the upper bound.'}
    if($Protected.ContainsKey([string]$Row.nameID)){throw 'That name is reserved for a protected base fighter. Choose a unique custom name.'}
    $inventory=@(Get-CreatorInventory $Folder)
    $same=@($inventory | Where-Object {$_.row.nameID -ieq $Row.nameID})
    $fresh=$null
    if($null -ne $Editing){
        if([string]$Row.nameID -cne [string]$Editing.row.nameID){throw 'Existing names are locked. Duplicate the profile to use a new name.'}
        $matches=@($inventory | Where-Object {$_.path -ieq $Editing.path -and $_.index -eq $Editing.index})
        if($matches.Count -ne 1 -or $matches[0].hash -cne $Editing.hash){throw 'The source file changed. Refresh and reopen the fighter before editing.'}
        if($same.Count -ne 1){throw 'Duplicate fighter name in the folder. Keep only one copy before editing.'}
        $fresh=$matches[0]
    }else{
        if($same.Count -gt 0){throw 'A fighter with that name already exists in CustomBoxers.'}
        if($inventory.Count -ge 200){throw 'CustomBoxers has reached the 200-profile safety cap.'}
    }
    # Validate other files with the same loader rules (conflicting duplicates, schema).
    [void]@(Get-BoxerFolderProfiles $Folder)
    $clean=Copy-CreatorRow $Row
    if($clean.PSObject.Properties.Name -ccontains 'customID'){$clean.PSObject.Properties.Remove('customID')}
    if($null -ne $fresh){
        $dest=$fresh.path
        $items=@($fresh.rows)
        $items[$fresh.index]=$clean
        if($fresh.isArray){$document=$items}else{$document=$clean}
    }else{
        $slug=Get-CreatorFilenameStem ([string]$clean.nameID)
        $dest=Join-Path $Folder ($slug+'.json')
        if(Test-Path -LiteralPath $dest){throw 'A file with this sanitized fighter filename already exists. Choose a different unique name; no file was replaced.'}
        $document=$clean
    }
    $temp=Join-Path $Folder ('.creator-'+[Guid]::NewGuid().ToString('N')+'.tmp')
    $backup=$null
    try{
        $json=ConvertTo-Json -InputObject $document -Depth 100
        [IO.File]::WriteAllText($temp,$json,(New-Object System.Text.UTF8Encoding($false)))
        $check=@(ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($temp)))
        if($check.Count -eq 1 -and $check[0] -is [array]){$check=@($check[0])}
        if($null -ne $fresh){
            if($check.Count -ne $fresh.rows.Count){throw 'Profile array count changed unexpectedly.'}
            for($i=0;$i -lt $check.Count;$i++){
                Assert-BoxerPreset $check[$i] $template
                $expected=$items[$i]
                if((ConvertTo-Json -InputObject $check[$i] -Compress -Depth 100) -cne (ConvertTo-Json -InputObject $expected -Compress -Depth 100)){throw 'Profile round-trip verification failed.'}
            }
            if((Get-CreatorFileHash $dest) -cne $fresh.hash){throw 'Profile changed before saving. Reopen it.'}
            [void](New-Item -ItemType Directory -Path $BackupDir -Force)
            $backup=Join-Path $BackupDir ('creator-'+[Guid]::NewGuid().ToString('N')+'.json.bak')
            [IO.File]::Replace($temp,$dest,$backup)
        }else{
            if($check.Count -ne 1){throw 'New fighter round-trip verification failed.'}
            Assert-BoxerPreset $check[0] $template
            if(!(Test-MatchesFolderProfile $check[0] $clean)){throw 'New fighter round-trip values changed.'}
            # Move refuses to overwrite an existing filename.
            [IO.File]::Move($temp,$dest)
        }
    }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
    return [pscustomobject]@{path=$dest;backup=$backup;name=[string]$clean.nameID}
}
function Get-ManagedBoxerTuneCandidates($Base,$Profiles,$Ownership,$Protected,$BaselineIds){
    $idCounts=@{};$nameCounts=@{};$byName=@{};$owned=@{}
    foreach($row in $Base.rows){
        $id=[string]$row.customID;$name=[string]$row.nameID
        if(!$idCounts.ContainsKey($id)){$idCounts[$id]=0};$idCounts[$id]++
        if(!$nameCounts.ContainsKey($name)){$nameCounts[$name]=0};$nameCounts[$name]++
    }
    foreach($p in $Profiles){$byName[[string]$p.row.nameID]=$p.row}
    foreach($p in $Ownership.entries){$owned[[string]$p.id]=[string]$p.name}
    for($i=0;$i -lt $Base.rows.Count;$i++){
        $row=$Base.rows[$i];$id=[string]$row.customID;$name=[string]$row.nameID
        if(!$name -or !$id -or $Protected.ContainsKey($name) -or $BaselineIds.ContainsKey($id)){continue}
        if($idCounts[$id] -ne 1 -or $nameCounts[$name] -ne 1 -or !(Test-FolderManagedId $id)){continue}
        if(!$owned.ContainsKey($id) -or $owned[$id] -cne $name -or !$byName.ContainsKey($name)){continue}
        $preset=$byName[$name]
        if([string]$preset.nameID -cne $name){continue}
        $changes=@()
        foreach($key in @(Get-CreatorEditableKeys)){
            if($row.PSObject.Properties.Name -cnotcontains $key){continue}
            if(!(Test-FolderValueEqual $row.$key $preset.$key)){$changes+=$key}
        }
        if($changes.Count -gt 0){[pscustomobject]@{index=$i;id=$id;name=$name;preset=$preset;fields=$changes}}
    }
}
function Update-ManagedBoxerTuning($Base,$Profiles,$Ownership,$Protected,$BaselineIds){
    $candidates=@(Get-ManagedBoxerTuneCandidates $Base $Profiles $Ownership $Protected $BaselineIds)
    if($candidates.Count -eq 0){return [pscustomobject]@{base=$Base;count=0}}
    Show-Page 'Apply Custom Boxer Stat / Appearance Edits' -Color Yellow
    Show-Note 'Only verified folder-managed slots are eligible. Each approval applies the displayed profile fields; saved ID, record, vitals and other fields remain unchanged.'
    $raw=@(Get-RawFolderRows $Base.value)
    if($raw.Count -ne $Base.rows.Count){throw 'Saved fighter tokens could not be verified. No tuning made.'}
    $rows=@($Base.rows);$count=0
    foreach($candidate in $candidates){
        $i=$candidate.index
        Show-Note ("Fighter: "+$candidate.name)
        foreach($field in $candidate.fields){
            $old=ConvertTo-Json -InputObject $rows[$i].$field -Compress -Depth 10
            $new=ConvertTo-Json -InputObject $candidate.preset.$field -Compress -Depth 10
            Show-Note ("  "+$field+": "+$old+" -> "+$new)
        }
        if((Read-Choice 'Apply these changes to this saved fighter? (Y/N, Enter = N)' @('Y','N') 'N') -ne 'Y'){continue}
        $edited=Copy-CreatorRow $rows[$i]
        $preset=Copy-CreatorRow $candidate.preset
        foreach($field in $candidate.fields){$edited.$field=$preset.$field}
        $rows[$i]=$edited
        $raw[$i]=ConvertTo-Json -InputObject $edited -Compress -Depth 100
        $count++
    }
    if($count -eq 0){return [pscustomobject]@{base=$Base;count=0}}
    return [pscustomobject]@{base=[pscustomobject]@{rows=$rows;value=('['+($raw -join ',')+']')};count=$count}
}
