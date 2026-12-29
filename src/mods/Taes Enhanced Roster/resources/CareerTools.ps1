# Career save tools for the Cheats and Custom Roster++ tabs. Only the named values change; the rest of
# the save keeps its exact text. A recovery copy is made before every change.
$script:ModCareerSpecial='Santa|Grinch'
$script:ModLookFields=@('skinCol','hairStyle','hairCol','faceStyle','height','fat','flagStyle','patternStyle','patternCol','patternMod','shortsCol','waistbandCol','hemCol','glovesCol','wrapsCol','bootsCol','lacesCol','tattooStyle','tattooCol','secondaryCol')
function Get-ModSaveFolder {return (Join-Path $env:LOCALAPPDATA 'new_boxing_game_0_1\savedata')}
function Get-ModCareerCheatSlots {
    $folder=Get-ModSaveFolder
    if(Test-Path -LiteralPath $folder -PathType Container){
        Get-ChildItem -LiteralPath $folder -File -Filter 'slot_*.json' | Where-Object {$_.Name -match '^slot_[0-9]+\.json$' -and !(($_.Attributes -band [IO.FileAttributes]::ReparsePoint))} | Sort-Object Name
    }
}
function Get-ModCheatBackupDir([string]$Root){
    if([string]::IsNullOrWhiteSpace($Root)){throw 'Select a valid Bruisers game folder.'}
    return (Join-Path ([IO.Path]::GetFullPath($Root)) 'mods\Taes Enhanced Roster\backups\cheats')
}
function Get-ModCareerFile([string]$Root,[string]$Slot,[string]$Kind){
    if($Slot -notmatch '^slot_[0-9]+\.json$' -or $Kind -notmatch '^(cash|skillPoints|look|potential|mob)\.receipt$|^(name|career|career-meta|career-info|rematch|rematch-info)$'){throw 'Invalid career file selection.'}
    return (Join-Path (Get-ModCheatBackupDir $Root) ($Slot+'.'+$Kind+'.json'))
}
# --- Reading. Finds the members of one JSON object, or the items of one array, by position.
function Get-ModJsonParts([string]$Raw,[int]$Start){
    $rx=[regex]'"(?:\\.|[^"\\])*"|[{}\[\],:]'
    $m=$rx.Match($Raw,$Start)
    if(!$m.Success -or $m.Index -ne $Start -or $m.Value -notin @('{','[')){throw 'Unexpected career save layout.'}
    $isObject=($m.Value -eq '{');$depth=1;$key=$null;$from=$Start+1;$parts=New-Object 'System.Collections.Generic.List[object]'
    $m=$m.NextMatch()
    while($m.Success){
        $t=$m.Value
        if($t -eq '{' -or $t -eq '['){$depth++}
        elseif($t -eq '}' -or $t -eq ']'){$depth--}
        elseif($depth -eq 1 -and $t -eq ':' -and $isObject){$from=$m.Index+1}
        elseif($depth -eq 1 -and $t[0] -eq '"' -and $isObject -and $null -eq $key){$key=$t.Substring(1,$t.Length-2)}
        if($depth -eq 0 -or ($depth -eq 1 -and $t -eq ',')){
            $to=$m.Index
            while($from -lt $to -and [char]::IsWhiteSpace($Raw[$from])){$from++}
            while($to -gt $from -and [char]::IsWhiteSpace($Raw[$to-1])){$to--}
            if($to -gt $from){$parts.Add([pscustomobject]@{key=$key;index=$from;length=$to-$from;text=$Raw.Substring($from,$to-$from)})}
            $key=$null;$from=$m.Index+1
            if($depth -eq 0){return ,$parts}
        }
        $m=$m.NextMatch()
    }
    throw 'Unexpected end of the career save.'
}
function Get-ModSaveObject([string]$Raw,[string]$Name){
    $m=[regex]::Matches($Raw,'"'+$Name+'"\s*:\s*(?=\{)')
    if($m.Count -ne 1){throw 'Unrecognized or empty career slot.'}
    $map=@{}
    foreach($part in (Get-ModJsonParts $Raw ($m[0].Index+$m[0].Length))){$map[$part.key]=$part}
    return $map
}
function Get-ModSaveScalar([string]$Raw,[string]$Field){
    $m=[regex]::Matches($Raw,'"'+$Field+'"\s*:\s*(?<value>-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)(?=\s*[,}])')
    if($m.Count -ne 1){throw 'Expected exactly one numeric career field.'}
    $v=$m[0].Groups['value']
    return [pscustomobject]@{key=$Field;index=$v.Index;length=$v.Length;text=$v.Value}
}
function ConvertTo-ModNumber([string]$Text){
    $n=0.0
    if(![double]::TryParse($Text,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$n) -or [double]::IsNaN($n) -or [double]::IsInfinity($n)){throw 'Career field could not be validated.'}
    return $n
}
# The game writes names plainly, so they are read back instead of compared as text.
function Read-ModJsonString([string]$Text){
    if(!$Text -or $Text[0] -ne '"'){return ''}
    return [string](ConvertFrom-Json -InputObject ('{"v":'+$Text+'}')).v
}
function ConvertTo-ModJsonString([string]$Text){return ('"'+$Text.Replace('\','\\').Replace('"','\"')+'"')}
function Get-ModCareerInfo([string]$Raw){
    if(!$Raw.TrimEnd().EndsWith('}')){throw 'The career save is not complete yet.'}
    $id=[regex]::Matches($Raw,'"careerID"\s*:\s*"(?<id>(?:\\.|[^"\\])+)"')
    if($id.Count -ne 1){throw 'Unrecognized or empty career slot.'}
    $p=Get-ModSaveObject $Raw 'fighterPlayer'
    foreach($key in @('nameID','age','wins','losses','draws','scarTissue')){if(!$p.ContainsKey($key)){throw 'Unrecognized or empty career slot.'}}
    $num=@{}
    foreach($key in @('cash','skillPoints','professionalStatus','heartDamage','winsAmateur','lossesAmateur','drawsAmateur','winsBareknuckle','lossesBareknuckle','drawsBareknuckle')){$num[$key]=ConvertTo-ModNumber (Get-ModSaveScalar $Raw $key).text}
    foreach($key in @('age','wins','losses','draws','scarTissue')){$num[$key]=ConvertTo-ModNumber $p[$key].text}
    $level='Amateur';$set=@('winsAmateur','lossesAmateur','drawsAmateur')
    if($num.professionalStatus -eq 2){$level='Pro';$set=@('wins','losses','draws')}
    elseif($num.professionalStatus -eq 0){$level='Bare-Knuckle';$set=@('winsBareknuckle','lossesBareknuckle','drawsBareknuckle')}
    $fights=0;foreach($key in @('wins','losses','draws','winsAmateur','lossesAmateur','drawsAmateur','winsBareknuckle','lossesBareknuckle','drawsBareknuckle')){$fights+=$num[$key]}
    $opponent='';$o=[regex]::Match($Raw,'"fighterOpponent"\s*:\s*(?=\{)')
    if($o.Success){$parts=Get-ModSaveObject $Raw 'fighterOpponent';if($parts.ContainsKey('nameID')){$opponent=Read-ModJsonString $parts.nameID.text}}
    # The game's own list of fights. It also has the draws that the record can miss.
    $log=$fights;$lastFight='';$list=Get-ModSaveList $Raw 'fightLog'
    if($null -ne $list){
        $log=$list.Count
        if($log -gt 0){$n=[regex]::Match($list[$log-1].text,'"name"\s*:\s*(?<value>"(?:\\.|[^"\\])*")');if($n.Success){$lastFight=Read-ModJsonString $n.Groups['value'].Value}}
    }
    return [pscustomobject]@{
        log=$log;lastFight=$lastFight
        careerID=$id[0].Groups['id'].Value;name=(Read-ModJsonString $p.nameID.text)
        level=$level;age=$num.age;record=('{0:0}-{1:0}-{2:0}' -f $num[$set[0]],$num[$set[1]],$num[$set[2]])
        cash=$num.cash;skillPoints=$num.skillPoints;heartDamage=$num.heartDamage;scarTissue=$num.scarTissue;fights=$fights;opponent=$opponent
    }
}
# --- Writing
function Set-ModJsonText([string]$Raw,$Changes){
    # From the end, so earlier positions stay correct.
    foreach($c in @($Changes | Sort-Object {[int]$_.index} -Descending)){$Raw=$Raw.Substring(0,$c.index)+$c.new+$Raw.Substring($c.index+$c.length)}
    return $Raw
}
function Open-ModCareer([string]$Root,[string]$Slot){
    Assert-ModCheatClosed $Root
    $found=@(Get-ModCareerCheatSlots | Where-Object {$_.Name -ceq $Slot})
    if($found.Count -ne 1){throw 'Select an existing career slot.'}
    [void][IO.Directory]::CreateDirectory((Get-ModCheatBackupDir $Root))
    $path=$found[0].FullName;$raw=[IO.File]::ReadAllText($path)
    return [pscustomobject]@{root=$Root;slot=$Slot;path=$path;raw=$raw;hash=(Get-ModCheatFileHash $path);info=(Get-ModCareerInfo $raw)}
}
function Save-ModCareer($Career,[string]$Text,[string]$Tag){
    [void](ConvertFrom-Json -InputObject $Text);[void](Get-ModCareerInfo $Text)
    $id=[Guid]::NewGuid().ToString('N')
    $temp=$Career.path+'.tae-cheat-'+$id+'.tmp'
    $swap=$Career.path+'.tae-cheat-'+$id+'.rollback'
    $backup=Join-Path (Get-ModCheatBackupDir $Career.root) ($Career.slot+'.'+$Tag+'.'+$id+'.bak')
    try{
        [IO.File]::WriteAllText($temp,$Text,[Text.UTF8Encoding]::new($false))
        Assert-ModCheatClosed $Career.root
        if((Get-ModCheatFileHash $Career.path) -cne $Career.hash){throw 'The save changed while preparing. Nothing was changed. Try again.'}
        [IO.File]::Copy($Career.path,$backup,$false)
        if((Get-ModCheatFileHash $backup) -cne $Career.hash){throw 'The recovery copy did not pass its check. Nothing was changed.'}
        [IO.File]::Replace($temp,$Career.path,$swap)
        if([IO.File]::ReadAllText($Career.path) -cne $Text){throw 'The save did not pass its check. A recovery copy is in backups\cheats.'}
        if(Test-Path -LiteralPath $swap){Remove-Item -LiteralPath $swap -Force}
    }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
    # Keep the newest 40 automatic recovery copies.
    $old=@(Get-ChildItem -LiteralPath (Get-ModCheatBackupDir $Career.root) -File -Filter '*.bak' | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 40)
    foreach($file in $old){try{Remove-Item -LiteralPath $file.FullName -Force}catch{}}
}
function Read-ModCareerRecord([string]$Path){
    if(!(Test-Path -LiteralPath $Path -PathType Leaf)){return $null}
    try{return (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path)))}catch{return $null}
}
function Write-ModCareerRecord([string]$Path,$Record){
    $temp=$Path+'.tmp-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::WriteAllText($temp,(ConvertTo-Json -InputObject $Record -Depth 6 -Compress),[Text.UTF8Encoding]::new($false))
        if(Test-Path -LiteralPath $Path){Remove-Item -LiteralPath $Path -Force}
        [IO.File]::Move($temp,$Path)
    }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
}
# --- Career Money and Career Training. The receipt remembers one change; Undo works only while the
# value is still what that change left.
function Test-ModUndoValue([string]$Root,[string]$Slot,[string]$Field,$Info){
    $r=Read-ModCareerRecord (Get-ModCareerFile $Root $Slot ($Field+'.receipt'))
    if($null -eq $r -or $null -eq $Info -or [string]$r.careerID -cne $Info.careerID -or [string]$r.field -cne $Field){return $false}
    try{return ((ConvertTo-ModNumber ([string]$r.applied)) -eq $Info.$Field -and (ConvertTo-ModNumber ([string]$r.original)) -ge 0)}catch{return $false}
}
function Set-ModCareerValue([string]$Root,[string]$Slot,[ValidateSet('cash','skillPoints')][string]$Field,[ValidateSet('Add','Lose','Undo')][string]$How,[double]$Amount=0){
    $career=Open-ModCareer $Root $Slot
    $now=Get-ModSaveScalar $career.raw $Field;$value=$career.info.$Field
    $receiptPath=Get-ModCareerFile $Root $Slot ($Field+'.receipt')
    $limit=999999999999;if($Field -eq 'skillPoints'){$limit=9999}
    if($How -eq 'Undo'){
        if(!(Test-ModUndoValue $Root $Slot $Field $career.info)){throw 'There is no change to undo, or the value changed since then.'}
        $next=[string](Read-ModCareerRecord $receiptPath).original
        if($next -notmatch '^(?:0|[1-9][0-9]*)(?:\.[0-9]+)?$'){throw 'There is no change to undo.'}
    }else{
        if($How -eq 'Add'){
            if(($Field -eq 'cash' -and $Amount -notin @(1000,5000,10000,25000,50000)) -or ($Field -eq 'skillPoints' -and $Amount -notin @(1,2,3,5,10))){throw 'Unsupported amount.'}
            $target=[Math]::Max(0,$value)+$Amount
            if($target -gt $limit){throw 'That is the most this option can add.'}
        }else{$target=0}
        if($target -eq $value){return 'Already 0. Nothing was changed.'}
        $next=([decimal]$target).ToString('0.##',[Globalization.CultureInfo]::InvariantCulture)
    }
    $text=Set-ModJsonText $career.raw @([pscustomobject]@{index=$now.index;length=$now.length;new=$next})
    if((Get-ModCareerInfo $text).$Field -ne (ConvertTo-ModNumber $next)){throw 'The new value did not pass its check. Nothing was changed.'}
    Save-ModCareer $career $text $Field
    if($How -eq 'Undo'){Remove-Item -LiteralPath $receiptPath -Force}
    else{Write-ModCareerRecord $receiptPath ([ordered]@{careerID=$career.info.careerID;field=$Field;original=$now.text;applied=$next})}
    $label='Career money';$show='$'+(ConvertTo-ModNumber $next).ToString('N0',[Globalization.CultureInfo]::InvariantCulture)
    if($Field -eq 'skillPoints'){$label='Available skill points';$show=(ConvertTo-ModNumber $next).ToString('0.##',[Globalization.CultureInfo]::InvariantCulture)}
    return "${label}: $show."
}
function Invoke-ModCareerHeal([string]$Root,[string]$Slot){
    $career=Open-ModCareer $Root $Slot
    if($career.info.heartDamage -le 0 -and $career.info.scarTissue -le 0){return 'Your boxer is already healthy. Nothing was changed.'}
    $heart=Get-ModSaveScalar $career.raw 'heartDamage';$scar=(Get-ModSaveObject $career.raw 'fighterPlayer').scarTissue
    $text=Set-ModJsonText $career.raw @([pscustomobject]@{index=$heart.index;length=$heart.length;new='0.0'},[pscustomobject]@{index=$scar.index;length=$scar.length;new='0.0'})
    $after=Get-ModCareerInfo $text
    if($after.heartDamage -ne 0 -or $after.scarTissue -ne 0){throw 'The new values did not pass their check. Nothing was changed.'}
    Save-ModCareer $career $text 'heal'
    return "$($career.info.name) is healed. Heart damage and scar tissue are 0."
}
# --- Attribute Potential. In Destiny Mode the game gives each skill its own limit from 15 to 24. A career
# without Destiny Mode has 24 everywhere. The order is the game's own.
$script:ModSkillNames=@('Speed','Power','Agility','Stamina','Heart','Grit')
$script:ModSkillTop=24
function Get-ModSaveList([string]$Raw,[string]$Field){
    $m=[regex]::Matches($Raw,'"'+$Field+'"\s*:\s*(?=\[)')
    if($m.Count -ne 1){return $null}
    return ,(Get-ModJsonParts $Raw ($m[0].Index+$m[0].Length))
}
# Null when the save has no readable limits, so the rest of the page keeps working.
function Get-ModPotential([string]$Raw){
    try{
        $caps=Get-ModSaveList $Raw 'skillCap';$seen=Get-ModSaveList $Raw 'skillCapRevealed'
        $skill=Get-ModJsonParts $Raw (Get-ModSaveObject $Raw 'fighterPlayer').skill.index
        if($null -eq $caps -or $null -eq $seen -or $caps.Count -ne 6 -or $seen.Count -ne 6 -or $skill.Count -ne 6){return $null}
        $rows=@();for($i=0;$i -lt 6;$i++){
            if($seen[$i].text -cnotmatch '^(?:true|false|[01](?:\.0+)?)$'){return $null}
            $rows+=[pscustomobject]@{name=$script:ModSkillNames[$i];cap=(ConvertTo-ModNumber $caps[$i].text);known=($seen[$i].text -cmatch '^(?:true|1)');skill=(ConvertTo-ModNumber $skill[$i].text);capPart=$caps[$i];seenPart=$seen[$i]}
        }
        return [pscustomobject]@{rows=$rows;open=(@($rows | Where-Object {$_.cap -lt $script:ModSkillTop}).Count -eq 0)}
    }catch{return $null}
}
# Undo is refused once a skill has passed its old limit, because the game would cut that skill back.
function Get-ModPotentialUndo([string]$Root,[string]$Slot,$Info,$Potential){
    $none=[pscustomobject]@{can=$false;past='';fields=@()}
    if($null -eq $Info -or $null -eq $Potential){return $none}
    $r=Read-ModCareerRecord (Get-ModCareerFile $Root $Slot 'potential.receipt')
    if($null -eq $r -or [string]$r.careerID -cne $Info.careerID -or @($r.fields).Count -ne 6){return $none}
    try{
        $past=@();for($i=0;$i -lt 6;$i++){
            $f=@($r.fields)[$i];$row=$Potential.rows[$i];$old=ConvertTo-ModNumber ([string]$f.cap)
            if([string]$f.seen -cnotmatch '^(?:true|false|[01](?:\.0+)?)$' -or $row.cap -ne [Math]::Max($old,$script:ModSkillTop)){return $none}
            if($row.skill -gt $old){$past+=$row.name}
        }
        return [pscustomobject]@{can=($past.Count -eq 0);past=($past -join ', ');fields=@($r.fields)}
    }catch{return $none}
}
function Set-ModPotential([string]$Root,[string]$Slot,[ValidateSet('Unlock','Undo')][string]$How){
    $career=Open-ModCareer $Root $Slot;$now=Get-ModPotential $career.raw;$changes=@();$log=@()
    if($null -eq $now){throw 'The skill limits could not be read in this career. Nothing was changed.'}
    if($How -eq 'Undo'){
        $undo=Get-ModPotentialUndo $Root $Slot $career.info $now
        if($undo.past){throw ('Already trained past the old limit: '+$undo.past+'. Going back would lower it, so nothing was changed.')}
        if(!$undo.can){throw 'There is no change to undo, or the limits changed since then.'}
    }elseif($now.open){return 'Every skill can already reach 24. Nothing was changed.'}
    for($i=0;$i -lt 6;$i++){
        $row=$now.rows[$i]
        if($How -eq 'Undo'){$cap=[string]$undo.fields[$i].cap;$seen=[string]$undo.fields[$i].seen}
        else{
            $cap=$row.capPart.text;if($row.cap -lt $script:ModSkillTop){$cap='24.0'}
            # Shown as known, so the trainer does not report 24 as a limit he found.
            $seen='true';if($row.seenPart.text -cmatch '^[01]'){$seen='1.0'}
            $log+=[ordered]@{cap=$row.capPart.text;seen=$row.seenPart.text}
        }
        $changes+=[pscustomobject]@{index=$row.capPart.index;length=$row.capPart.length;new=$cap}
        $changes+=[pscustomobject]@{index=$row.seenPart.index;length=$row.seenPart.length;new=$seen}
    }
    $text=Set-ModJsonText $career.raw $changes;$after=Get-ModPotential $text
    if($null -eq $after -or ($How -eq 'Unlock' -and !$after.open)){throw 'The new limits did not pass their check. Nothing was changed.'}
    for($i=0;$i -lt 6;$i++){if($after.rows[$i].skill -ne $now.rows[$i].skill){throw 'The new limits did not pass their check. Nothing was changed.'}}
    Save-ModCareer $career $text 'potential'
    $path=Get-ModCareerFile $Root $Slot 'potential.receipt'
    if($How -eq 'Undo'){Remove-Item -LiteralPath $path -Force;return "$($career.info.name)'s old skill limits are back."}
    Write-ModCareerRecord $path ([ordered]@{careerID=$career.info.careerID;fields=@($log)})
    return "$($career.info.name) can now train every skill up to 24."
}
# --- Calm the Mob. The game keeps one number from -5 to 5. Below 0 the mob can take cash, and -5 starts the
# shootout. After its last-chance warning any drop goes straight to -5, so that warning is cleared too.
$script:ModMobTop=5
function Test-ModSaveTrue($Part){return ($null -ne $Part -and [string]$Part.text -cmatch '^(?:true|1(?:\.0+)?)$')}
# Null when the save cannot be read this way, so the rest of the page keeps working.
function Get-ModMob([string]$Raw){
    try{
        $mob=Get-ModSaveObject $Raw 'mobStats';$hit=Get-ModSaveObject $Raw 'cutsceneMobTimeToKill';$bed=Get-ModSaveObject $Raw 'cutsceneMobHospital'
        $met=[regex]::Matches($Raw,'"darkWebUsed"\s*:\s*(?<v>true|false|[01](?:\.0+)?)(?=\s*[,}])')
        if($met.Count -ne 1 -or !$mob.ContainsKey('friendliness')){return $null}
        $mood=ConvertTo-ModNumber $mob.friendliness.text
        $why='';if((Test-ModSaveTrue $hit.completed) -or (Test-ModSaveTrue $bed.completed)){$why='Over'}
        elseif($met[0].Groups['v'].Value -cnotmatch '^(?:true|1)'){$why='NotMet'}
        elseif((Test-ModSaveTrue $hit.activated) -or $mood -le -5){$why='Coming'}
        $chance=$null;if($mob.ContainsKey('lastChance')){$chance=$mob.lastChance}
        return [pscustomobject]@{mood=$mood;part=$mob.friendliness;chance=$chance;last=(Test-ModSaveTrue $chance);why=$why}
    }catch{return $null}
}
function Test-ModUndoMob([string]$Root,[string]$Slot,$Info,$Mob){
    if($null -eq $Info -or $null -eq $Mob -or $Mob.why){return $false}
    $r=Read-ModCareerRecord (Get-ModCareerFile $Root $Slot 'mob.receipt')
    if($null -eq $r -or [string]$r.careerID -cne $Info.careerID){return $false}
    return ($Mob.mood -eq $script:ModMobTop -and !$Mob.last -and [string]$r.mood -cmatch '^-?[0-5](?:\.[0-9]+)?$' -and [string]$r.chance -cmatch '^(?:|true|false|[01](?:\.0+)?)$')
}
function Set-ModMob([string]$Root,[string]$Slot,[ValidateSet('Calm','Undo')][string]$How){
    $career=Open-ModCareer $Root $Slot;$now=Get-ModMob $career.raw;$path=Get-ModCareerFile $Root $Slot 'mob.receipt'
    if($null -eq $now){throw 'The mob''s mood could not be read in this career. Nothing was changed.'}
    if($How -eq 'Undo'){
        if(!(Test-ModUndoMob $Root $Slot $career.info $now)){throw 'There is no change to undo, or the mob''s mood changed since then.'}
        $r=Read-ModCareerRecord $path;$mood=[string]$r.mood;$chance=[string]$r.chance
    }else{
        if($now.why){throw 'The mob cannot be calmed at this point of the story. Nothing was changed.'}
        if($now.mood -ge $script:ModMobTop -and !$now.last){return 'The mob is already as friendly as it gets. Nothing was changed.'}
        $mood='5.0';$chance='';if($null -ne $now.chance){$chance='false';if($now.chance.text -cmatch '^[01]'){$chance='0.0'}}
    }
    $changes=@([pscustomobject]@{index=$now.part.index;length=$now.part.length;new=$mood})
    if($null -ne $now.chance -and $chance){$changes+=[pscustomobject]@{index=$now.chance.index;length=$now.chance.length;new=$chance}}
    $text=Set-ModJsonText $career.raw $changes;$after=Get-ModMob $text
    if($null -eq $after -or $after.mood -ne (ConvertTo-ModNumber $mood) -or ($How -eq 'Calm' -and $after.last)){throw 'The new value did not pass its check. Nothing was changed.'}
    Save-ModCareer $career $text 'mob'
    if($How -eq 'Undo'){Remove-Item -LiteralPath $path -Force;return 'The mob feels the way it did before.'}
    $old='';if($null -ne $now.chance){$old=$now.chance.text}
    Write-ModCareerRecord $path ([ordered]@{careerID=$career.info.careerID;mood=$now.part.text;chance=$old})
    return "The mob is on good terms with $($career.info.name)."
}
# --- Career Backup
function Get-ModCareerMeta([string]$Slot){return (Join-Path (Get-ModSaveFolder) ($Slot -replace '^slot_','slot_md_'))}
function Get-ModCareerBackupInfo([string]$Root,[string]$Slot){
    $info=Read-ModCareerRecord (Get-ModCareerFile $Root $Slot 'career-info')
    if($null -eq $info -or !(Test-Path -LiteralPath (Get-ModCareerFile $Root $Slot 'career') -PathType Leaf)){return $null}
    return $info
}
function Copy-ModKeptFile([string]$From,[string]$To){
    $temp=$To+'.tmp-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::Copy($From,$temp,$false)
        if((Get-ModCheatFileHash $temp) -cne (Get-ModCheatFileHash $From)){throw 'The copy did not pass its check.'}
        if(Test-Path -LiteralPath $To){
            # The last one is kept until the next backup.
            $previous=$To+'.previous'
            if(Test-Path -LiteralPath $previous){Remove-Item -LiteralPath $previous -Force}
            [IO.File]::Move($To,$previous)
        }
        [IO.File]::Move($temp,$To)
    }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
}
function Save-ModCareerBackup([string]$Root,[string]$Slot){
    $career=Open-ModCareer $Root $Slot
    [void](ConvertFrom-Json -InputObject $career.raw)
    $copy=Get-ModCareerFile $Root $Slot 'career';$metaCopy=Get-ModCareerFile $Root $Slot 'career-meta'
    Copy-ModKeptFile $career.path $copy
    $meta=Get-ModCareerMeta $Slot
    if(Test-Path -LiteralPath $meta -PathType Leaf){Copy-ModKeptFile $meta $metaCopy}
    elseif(Test-Path -LiteralPath $metaCopy){Remove-Item -LiteralPath $metaCopy -Force}
    Write-ModCareerRecord (Get-ModCareerFile $Root $Slot 'career-info') ([ordered]@{careerID=$career.info.careerID;name=$career.info.name;fights=$career.info.fights;saved=[DateTime]::Now.ToString('yyyy-MM-dd HH:mm',[Globalization.CultureInfo]::InvariantCulture);hash=$career.hash})
    return "Career backed up: $($career.info.name), $($career.info.level), $($career.info.record)."
}
function Restore-ModCareerCopy([string]$Root,[string]$Slot,[string]$Copy,[string]$Hash,[string]$Tag){
    $career=Open-ModCareer $Root $Slot
    if(!(Test-Path -LiteralPath $Copy -PathType Leaf) -or (Get-ModCheatFileHash $Copy) -cne $Hash){throw 'The saved copy is missing or was changed. Nothing was changed.'}
    Save-ModCareer $career ([IO.File]::ReadAllText($Copy)) $Tag
}
function Restore-ModCareerBackup([string]$Root,[string]$Slot){
    $info=Get-ModCareerBackupInfo $Root $Slot
    if($null -eq $info){throw 'There is no backup for this career yet.'}
    Restore-ModCareerCopy $Root $Slot (Get-ModCareerFile $Root $Slot 'career') ([string]$info.hash) 'before-restore'
    $metaCopy=Get-ModCareerFile $Root $Slot 'career-meta'
    if(Test-Path -LiteralPath $metaCopy -PathType Leaf){[IO.File]::Copy($metaCopy,(Get-ModCareerMeta $Slot),$true)}
    return "Career restored: $($info.name), saved $($info.saved)."
}
# --- Rematch Last Fight. While the launcher is open it remembers the last save from before each fight.
$script:ModFightWatch=@{}
# Info is the career before the fight, After the career that has it.
function Save-ModFightCopy([string]$Root,[string]$Slot,[string]$Raw,$Info,$After){
    $dir=Get-ModCheatBackupDir $Root;[void][IO.Directory]::CreateDirectory($dir)
    $path=Get-ModCareerFile $Root $Slot 'rematch';$temp=$path+'.tmp-'+[Guid]::NewGuid().ToString('N')
    try{
        [void](ConvertFrom-Json -InputObject $Raw)
        [IO.File]::WriteAllText($temp,$Raw,[Text.UTF8Encoding]::new($false))
        $hash=Get-ModCheatFileHash $temp
        if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}
        [IO.File]::Move($temp,$path)
    }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
    Write-ModCareerRecord (Get-ModCareerFile $Root $Slot 'rematch-info') ([ordered]@{careerID=$Info.careerID;opponent=$(if($After.lastFight){$After.lastFight}else{$Info.opponent});fights=$Info.fights;after=$After.log;age=$Info.age;record=$Info.record;cash=$Info.cash;hash=$hash})
    Write-ModLog ('Rematch ready in '+$Slot+'.')
}
# The copy must be from right before the newest fight, never from an earlier one.
function Test-ModFightCopy($Kept,$Info){
    if($null -eq $Kept -or $null -eq $Info -or $null -eq $Kept.after -or [string]$Kept.careerID -cne $Info.careerID){return $false}
    return ([double]$Kept.after -eq $Info.log)
}
function Update-ModFightWatch([string]$Root){
    foreach($file in @(Get-ModCareerCheatSlots)){
        $key=[string]$file.LastWriteTimeUtc.Ticks+'|'+$file.Length
        $last=$script:ModFightWatch[$file.Name]
        if($null -ne $last -and $last.key -ceq $key){continue}
        try{
            $raw=[IO.File]::ReadAllText($file.FullName);$info=Get-ModCareerInfo $raw
            $kept=Read-ModCareerRecord (Get-ModCareerFile $Root $file.Name 'rematch-info')
            $have=Test-ModFightCopy $kept $info
            if($null -ne $last -and $last.info.careerID -ceq $info.careerID){
                # Exactly one new fight. A restored save can jump by more, and that is not a fight.
                if($info.log -eq ($last.info.log+1)){Save-ModFightCopy $Root $file.Name $last.raw $last.info $info}
            }elseif(!$have){
                # First look at this career: the game's own previous save may be from just before the fight.
                $old=[IO.Path]::ChangeExtension($file.FullName,'.backup')
                if(Test-Path -LiteralPath $old -PathType Leaf){
                    try{
                        $oldRaw=[IO.File]::ReadAllText($old);$oldInfo=Get-ModCareerInfo $oldRaw
                        if($oldInfo.careerID -ceq $info.careerID -and $oldInfo.log -eq ($info.log-1)){Save-ModFightCopy $Root $file.Name $oldRaw $oldInfo $info}
                    }catch{}
                }
            }
            $script:ModFightWatch[$file.Name]=[pscustomobject]@{key=$key;raw=$raw;info=$info}
        }catch{
            # Empty or half-written save: look again when it changes.
            if($null -ne $last){$last.key=$key}
            else{$script:ModFightWatch[$file.Name]=[pscustomobject]@{key=$key;raw='';info=[pscustomobject]@{careerID='';fights=0;log=0}}}
        }
    }
}
# After the launcher closes, FightWatch.ps1 keeps this going without a window while Bruisers runs. It waits a few
# minutes for the game, and stops when the game closes or a launcher is open again.
function Test-ModLauncherOpen {
    $mutex=$null
    try{return [Threading.Mutex]::TryOpenExisting('Local\BruiserEnhancedRosterDashboard',[ref]$mutex)}
    catch{return $false}finally{if($null -ne $mutex){$mutex.Dispose()}}
}
function Watch-ModFights([string]$Root,[int]$Pause=4000){
    $start=[DateTime]::UtcNow;$seen=$start;$played=$false
    while($true){
        $now=[DateTime]::UtcNow
        # The launcher that started this may need a moment to finish closing.
        if(($now-$start).TotalSeconds -gt 20 -and (Test-ModLauncherOpen)){return 'Launcher open'}
        $running=$true;try{$running=(@(Get-BruisersProcesses $Root).Count -gt 0)}catch{}
        if($running){$seen=$now;$played=$true}
        Update-ModFightWatch $Root
        $limit=300;if($played){$limit=30}
        if(($now-$seen).TotalSeconds -gt $limit){return 'Game closed'}
        Start-Sleep -Milliseconds $Pause
    }
}
function Get-ModRematch([string]$Root,[string]$Slot,$Info){
    if($null -eq $Info){return $null}
    $kept=Read-ModCareerRecord (Get-ModCareerFile $Root $Slot 'rematch-info')
    if(!(Test-ModFightCopy $kept $Info)){return $null}
    if(!(Test-Path -LiteralPath (Get-ModCareerFile $Root $Slot 'rematch') -PathType Leaf)){return $null}
    return $kept
}
function Invoke-ModRematch([string]$Root,[string]$Slot){
    $career=Open-ModCareer $Root $Slot
    $kept=Get-ModRematch $Root $Slot $career.info
    if($null -eq $kept){throw 'There is no saved fight to go back to.'}
    $path=Get-ModCareerFile $Root $Slot 'rematch'
    $copy=Get-ModCareerInfo ([IO.File]::ReadAllText($path))
    if($copy.careerID -cne $career.info.careerID -or $copy.log -ne ($career.info.log-1)){throw 'The saved copy is not from just before your last fight. Nothing was changed.'}
    Clear-ModRematchUndo $Root $Slot
    Restore-ModCareerCopy $Root $Slot $path ([string]$kept.hash) 'before-rematch'
    return "Your career is back to just before the fight with $($kept.opponent)."
}
# Undo Rematch: the recovery copy made right before the newest rematch.
function Get-ModRematchUndoFiles([string]$Root,[string]$Slot){
    $dir=Get-ModCheatBackupDir $Root
    if($Slot -notmatch '^slot_[0-9]+\.json$' -or !(Test-Path -LiteralPath $dir -PathType Container)){return}
    Get-ChildItem -LiteralPath $dir -File -Filter ($Slot+'.before-rematch.*.bak') | Sort-Object LastWriteTimeUtc -Descending
}
function Clear-ModRematchUndo([string]$Root,[string]$Slot){
    # The copies stay, under a name that is no longer offered.
    foreach($file in @(Get-ModRematchUndoFiles $Root $Slot)){[IO.File]::Move($file.FullName,$file.FullName.Replace('.before-rematch.','.old-rematch.'))}
}
$script:ModUndoViews=@{}
function Get-ModRematchUndo([string]$Root,[string]$Slot,$Info){
    if($null -eq $Info){return $null}
    $file=@(Get-ModRematchUndoFiles $Root $Slot) | Select-Object -First 1
    if($null -eq $file){return $null}
    $view=$script:ModUndoViews[$file.FullName]
    if($null -eq $view){
        $copy=$null;try{$copy=Get-ModCareerInfo ([IO.File]::ReadAllText($file.FullName))}catch{}
        $view=[pscustomobject]@{path=$file.FullName;info=$copy};$script:ModUndoViews[$file.FullName]=$view
    }
    if($null -eq $view.info -or $view.info.careerID -cne $Info.careerID){return $null}
    return $view
}
function Undo-ModRematch([string]$Root,[string]$Slot){
    $career=Open-ModCareer $Root $Slot
    $undo=Get-ModRematchUndo $Root $Slot $career.info
    if($null -eq $undo){throw 'There is no rematch to undo.'}
    Restore-ModCareerCopy $Root $Slot $undo.path (Get-ModCheatFileHash $undo.path) 'rematch-undo'
    Clear-ModRematchUndo $Root $Slot
    return "The rematch is undone. $($undo.info.name) is back at age $($undo.info.age), $($undo.info.record)."
}
# --- Import Look to Career
function Test-ModSpecialName([string]$Name){return ($Name -cmatch $script:ModCareerSpecial)}
function Get-ModNameChanges([string]$Raw,[string]$Old,[string]$New){
    # The career name, and every fighter record that carries it (the player and his ladder places).
    $to=ConvertTo-ModJsonString $New
    foreach($m in [regex]::Matches($Raw,'"(?:myName|nameID)"\s*:\s*(?<value>"(?:\\.|[^"\\])*")')){
        $v=$m.Groups['value'];if((Read-ModJsonString $v.Value) -cne $Old){continue}
        [pscustomobject]@{index=$v.Index;length=$v.Length;new=$to}
    }
}
function Set-ModCareerMetaName([string]$Slot,[string]$Old,[string]$New){
    # Only the name shown on the load screen. The game writes it again on the next save.
    try{
        $path=Get-ModCareerMeta $Slot
        if(!(Test-Path -LiteralPath $path -PathType Leaf)){return}
        $raw=[IO.File]::ReadAllText($path)
        $m=[regex]::Match($raw,'"save_name"\s*:\s*(?<value>"(?:\\.|[^"\\])*")')
        $v=$m.Groups['value']
        if(!$m.Success -or (Read-ModJsonString $v.Value) -cne $Old){return}
        $text=$raw.Substring(0,$v.Index)+(ConvertTo-ModJsonString $New)+$raw.Substring($v.Index+$v.Length)
        [void](ConvertFrom-Json -InputObject $text);[IO.File]::WriteAllText($path,$text,[Text.UTF8Encoding]::new($false))
    }catch{Write-ModLog ('Load screen name: '+$_.Exception.Message) 'WARN'}
}
function Get-ModCareerLook([string]$Raw){
    $p=Get-ModSaveObject $Raw 'fighterPlayer';$look=[ordered]@{}
    foreach($key in $script:ModLookFields){if($p.ContainsKey($key)){$look[$key]=$p[$key].text}}
    return $look
}
function Test-ModUndoLook([string]$Root,[string]$Slot,[string]$Raw,$Info){
    $r=Read-ModCareerRecord (Get-ModCareerFile $Root $Slot 'look.receipt')
    if($null -eq $r -or $null -eq $Info -or [string]$r.careerID -cne $Info.careerID -or [string]$r.newName -cne $Info.name){return $false}
    try{
        $now=Get-ModCareerLook $Raw
        foreach($f in $r.fields){
            $key=[string]$f.key;if(!$now.Contains($key)){return $false}
            $is=ConvertTo-ModNumber $now[$key];$want=ConvertTo-ModNumber ([string]$f.after)
            # Green turns into a normal tone when the Holiday Pack is gone.
            if($is -ne $want -and !($key -eq 'skinCol' -and $want -eq 6 -and $is -eq 1)){return $false}
        }
        return $true
    }catch{return $false}
}
function Set-ModCareerLook($Career,$Fields,[string]$NewName,[string]$Tag){
    # Fields: key -> number text. Returns what changed, for the undo record.
    $p=Get-ModSaveObject $Career.raw 'fighterPlayer';$changes=@();$log=@()
    foreach($key in $script:ModLookFields){
        if(!$Fields.Contains($key) -or !$p.ContainsKey($key)){continue}
        [void](ConvertTo-ModNumber $p[$key].text);[void](ConvertTo-ModNumber ([string]$Fields[$key]))
        $changes+=[pscustomobject]@{index=$p[$key].index;length=$p[$key].length;new=[string]$Fields[$key]}
        $log+=[ordered]@{key=$key;before=$p[$key].text;after=[string]$Fields[$key]}
    }
    if($log.Count -lt 10){throw 'This career save has an unexpected layout. Nothing was changed.'}
    if($NewName -cne $Career.info.name){
        if(@(Get-ModNameChanges $Career.raw $NewName $NewName).Count -gt 0){throw "$NewName is already in this career. Nothing was changed."}
        $names=@(Get-ModNameChanges $Career.raw $Career.info.name $NewName)
        if($names.Count -lt 2){throw 'The career name could not be found in this save. Nothing was changed.'}
        $changes+=$names
    }
    $text=Set-ModJsonText $Career.raw $changes
    $after=Get-ModCareerInfo $text;$look=Get-ModCareerLook $text
    if($after.name -cne $NewName -or $after.careerID -cne $Career.info.careerID -or $after.cash -ne $Career.info.cash -or $after.skillPoints -ne $Career.info.skillPoints -or $after.record -cne $Career.info.record -or $after.age -ne $Career.info.age){throw 'The new look did not pass its check. Nothing was changed.'}
    foreach($item in $log){if([string]$look[$item.key] -cne $item.after){throw 'The new look did not pass its check. Nothing was changed.'}}
    Save-ModCareer $Career $text $Tag
    if($NewName -cne $Career.info.name){Set-ModCareerMetaName $Career.slot $Career.info.name $NewName}
    return ,$log
}
function Import-ModCareerLook([string]$Root,[string]$Slot,$Row){
    $career=Open-ModCareer $Root $Slot
    $boxer=[string]$Row.nameID;$pack=Test-ModPackInGame $Root;$special=Test-ModSpecialName $boxer
    if($special -and !$pack){throw 'This look needs the Holiday Pack. Install it at the top of Custom Roster++, then try again.'}
    $fields=[ordered]@{}
    foreach($key in $script:ModLookFields){if($Row.PSObject.Properties.Name -ccontains $key){$fields[$key]=([double]$Row.$key).ToString('0.0###############',[Globalization.CultureInfo]::InvariantCulture)}}
    if($special -and $boxer -match 'grinch'){$fields['skinCol']='6.0'}
    # Looks that follow the name need it. Going back to a regular look brings the career's own name back.
    $namePath=Get-ModCareerFile $Root $Slot 'name';$own=Read-ModCareerRecord $namePath
    $ownName='';if($null -ne $own -and [string]$own.careerID -ceq $career.info.careerID){$ownName=[string]$own.name}
    $newName=$career.info.name
    if($special){$newName=$boxer}elseif((Test-ModSpecialName $career.info.name) -and $ownName){$newName=$ownName}
    $log=Set-ModCareerLook $career $fields $newName 'look'
    if($special -and !(Test-ModSpecialName $career.info.name)){Write-ModCareerRecord $namePath ([ordered]@{careerID=$career.info.careerID;name=$career.info.name})}
    Write-ModCareerRecord (Get-ModCareerFile $Root $Slot 'look.receipt') ([ordered]@{careerID=$career.info.careerID;boxer=$boxer;oldName=$career.info.name;newName=$newName;fields=@($log)})
    if($newName -cne $career.info.name){return "Your career boxer now looks like $boxer and is named $newName."}
    return "$newName now looks like $boxer."
}
function Undo-ModCareerLook([string]$Root,[string]$Slot){
    $career=Open-ModCareer $Root $Slot
    if(!(Test-ModUndoLook $Root $Slot $career.raw $career.info)){throw 'There is no look to undo, or it changed since then.'}
    $path=Get-ModCareerFile $Root $Slot 'look.receipt';$r=Read-ModCareerRecord $path
    $fields=[ordered]@{};foreach($f in $r.fields){$fields[[string]$f.key]=[string]$f.before}
    if([string]$fields['skinCol'] -match '^6(\.0+)?$' -and !(Test-ModPackInGame $Root)){$fields['skinCol']='1.0'}
    [void](Set-ModCareerLook $career $fields ([string]$r.oldName) 'look-undo')
    Remove-Item -LiteralPath $path -Force
    return "The old look is back for $($r.oldName)."
}
# Remove Pack and Restore: careers that use Santa or The Grinch can go back to their own name and look.
function Get-ModSpecialCareers([string]$Root){
    foreach($file in @(Get-ModCareerCheatSlots)){
        try{
            $raw=[IO.File]::ReadAllText($file.FullName);$info=Get-ModCareerInfo $raw
            if(!(Test-ModSpecialName $info.name)){continue}
            $own=Read-ModCareerRecord (Get-ModCareerFile $Root $file.Name 'name')
            if($null -eq $own -or [string]$own.careerID -cne $info.careerID){continue}
            [pscustomobject]@{slot=$file.Name;name=$info.name;own=[string]$own.name;undo=(Test-ModUndoLook $Root $file.Name $raw $info)}
        }catch{}
    }
}
function Reset-ModSpecialCareer([string]$Root,$Entry){
    if($Entry.undo){
        $r=Read-ModCareerRecord (Get-ModCareerFile $Root $Entry.slot 'look.receipt')
        if([string]$r.oldName -ceq $Entry.own){return (Undo-ModCareerLook $Root $Entry.slot)}
    }
    # The look was changed again later, so only the name goes back.
    $career=Open-ModCareer $Root $Entry.slot
    [void](Set-ModCareerLook $career (Get-ModCareerLook $career.raw) $Entry.own 'name')
    return "The career name is $($Entry.own) again."
}
