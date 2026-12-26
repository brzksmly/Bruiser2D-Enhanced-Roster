param([string]$GameRoot,[switch]$UseCustomRoster,[string]$SaveFile,[switch]$LegacyRefresh,[switch]$EarlyAmateurRefresh,[switch]$FunctionsOnly)
$ErrorActionPreference='Stop'
if(!$FunctionsOnly){. (Join-Path $PSScriptRoot 'SetupUI.ps1')}
# Local-only career converter for eligible pre-fight saves.
$lookFields=@('skinCol','hairStyle','hairCol','faceStyle','pigment','height','fat','tattooStyle','flagStyle','patternStyle','patternCol','secondaryCol','shortsCol','waistbandCol','glovesCol','wrapsCol','bootsCol','lacesCol','boxingStyle','earlyKO')
$allowedFields=@($lookFields + @('skill','nameID','nameSoundFirst','nameSoundMiddle','nameSoundLast'))
$script:legacySkillPattern='("skill"\s*:\s*)\{\s*"value"\s*:\s*(\[[^\[\]{}]*\])\s*,\s*"Count"\s*:\s*6\s*\}'
function AssertGameClosed([string]$Root){
    if(!(Test-Path -LiteralPath $Root -PathType Container)){return}
    $gameExes=@(Get-ChildItem -LiteralPath $Root -Filter '*.exe' -File | ForEach-Object {$_.FullName})
    if($gameExes.Count -eq 0){return}
    foreach($proc in (Get-Process -ErrorAction SilentlyContinue)){
        $procPath=$null
        try{$procPath=$proc.Path}catch{}
        if($procPath -and $gameExes -contains $procPath){
            throw 'Bruisers appears to be running. Save and close the game completely before continuing.'
        }
    }
}

function PickFile([string]$Title,[string]$Initial,[string]$Filter){
    Add-Type -AssemblyName System.Windows.Forms
    $d=New-Object System.Windows.Forms.OpenFileDialog
    $d.Title=$Title;$d.Filter=$Filter;$d.CheckFileExists=$true
    if(Test-Path -LiteralPath $Initial -PathType Container){$d.InitialDirectory=$Initial}
    try {if($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK){return $d.FileName}}
    finally{$d.Dispose()}
    return $null
}
function ReadJson([string]$Path){ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path))}
# Parse roster arrays without passing a top-level JSON array through a
# pipeline array capture. Windows PowerShell 5.1 and PowerShell 7 have
# different ConvertFrom-Json enumeration behavior. Shipped files use an
# object wrapper; ordinary external array exports remain supported.
function ReadRows([string]$Path,[string]$Wrapper){
    $decoded=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path))
    if($null -eq $decoded){throw "Empty JSON list: $([IO.Path]::GetFileName($Path))"}
    if($decoded -is [PSCustomObject] -and $decoded.PSObject.Properties.Name -contains $Wrapper){
        $decoded=$decoded.$Wrapper
    }
    # Unwrap a single nested array if returned by an older parser or export.
    while($decoded -is [array] -and $decoded.Length -eq 1 -and $decoded[0] -is [array]){
        $decoded=$decoded[0]
    }
    $rows=@()
    foreach($row in $decoded){
        if($row -isnot [PSCustomObject]){throw "Unexpected list row in $([IO.Path]::GetFileName($Path))."}
        $rows+= $row
    }
    if($rows.Count -eq 0){throw "No records in $([IO.Path]::GetFileName($Path))."}
    # Return the array as ONE object. Callers assign directly, not @(ReadRows).
    return ,$rows
}
function J($v){ConvertTo-Json -InputObject $v -Depth 100 -Compress}
function Hash([string]$Path){(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()}
function SumSkills($a){$n=0.0;foreach($v in $a){$n += [double]$v};return $n}
function ValidFighter($f){
    if($null -eq $f -or $f -isnot [PSCustomObject] -or [string]::IsNullOrWhiteSpace([string]$f.nameID)){return $false}
    foreach($k in @($lookFields + @('nameSoundFirst','nameSoundMiddle','nameSoundLast','skill'))){
        if($f.PSObject.Properties.Name -notcontains $k){return $false}
    }
    if($f.skill -isnot [array] -or $f.skill.Length -ne 6){return $false}
    try{
        foreach($n in $f.skill){if((GetJsonKind $n) -ne 'number'){return $false};$v=[double]$n;if([double]::IsNaN($v) -or [double]::IsInfinity($v) -or $v -lt 0 -or $v -gt 25){return $false}}
        foreach($k in $lookFields){
            if($k -eq 'earlyKO'){if($f.$k -isnot [bool]){return $false}}
            else{if((GetJsonKind $f.$k) -ne 'number'){return $false};$v=[double]$f.$k;if([double]::IsNaN($v) -or [double]::IsInfinity($v) -or [math]::Abs($v) -gt 1000){return $false}}
        }
    }catch{return $false}
    return $true
}
function ShapeSkills($original,$template){
    $total=[int][math]::Round((SumSkills $original))
    $min=[int][math]::Max(1,([math]::Round(($original | Measure-Object -Minimum).Minimum)-2))
    $max=[int][math]::Min(25,([math]::Round(($original | Measure-Object -Maximum).Maximum)+2))
    $templateTotal=SumSkills $template
    if($templateTotal -le 0 -or $total -lt 6*$min -or $total -gt 6*$max){throw 'Unsupported fighter skill budget.'}
    $target=New-Object 'double[]' 6;$values=New-Object 'int[]' 6
    for($i=0;$i -lt 6;$i++){
        $target[$i]=$total*[double]$template[$i]/$templateTotal
        $values[$i]=[int][math]::Max($min,[math]::Min($max,[math]::Floor($target[$i]+0.5)))
    }
    $s=[int](SumSkills $values)
    while($s -ne $total){
        $direction=1;if($s -gt $total){$direction=-1}
        $bestI=-1;$bestScore=[double]::NegativeInfinity
        for($i=0;$i -lt 6;$i++){
            if(($values[$i]+$direction) -lt $min -or ($values[$i]+$direction) -gt $max){continue}
            $score=$direction*($target[$i]-$values[$i])
            if($score -gt $bestScore){$bestScore=$score;$bestI=$i}
        }
        if($bestI -lt 0){throw 'Could not balance boxer skill budget.'}
        $values[$bestI]+=$direction;$s+=$direction
    }
    # Emit scalar numbers; do not pass a New-Object array (with extended
    # PowerShell properties) into ConvertTo-Json as a single object.
    foreach($v in $values){[double]$v}
}
function PickProfile([string]$League,[string]$Old){
    if($alias.ContainsKey($Old) -and $best.ContainsKey($alias[$Old]) -and !$usedCanonical.ContainsKey($alias[$Old])){return [string]$alias[$Old]}
    if($League -eq 'Amateur'){return [string]$pool[$pool.Count-1]}
    foreach($n in $pool){if(!$usedCanonical.ContainsKey($n)){return [string]$n}}
    $n=$pool[$script:repeatIndex % $pool.Count];$script:repeatIndex++
    return [string]$n
}
function NewLabel([string]$Name,[string]$League){
    $label=$Name
    if($usedLabels.ContainsKey($label)){
        $label="$Name ($League)";$j=2
        while($usedLabels.ContainsKey($label)){$label="$Name ($League $j)";$j++}
    }
    $usedLabels[$label]=$true;$usedCanonical[$Name]=$true
    return $label
}
function ApplyFighter($Fighter,[string]$League,[string]$ForcedName){
    if([string]$Fighter.nameID -ceq $player){return}
    $old=[string]$Fighter.nameID
    if($identities.ContainsKey($old)){
        $name=$identities[$old].name;$label=$identities[$old].label
    }else{
        if($ForcedName){
            if(!$best.ContainsKey($ForcedName) -or $usedCanonical.ContainsKey($ForcedName)){throw 'A selected elite boxer is unavailable or duplicated.'}
            $name=$ForcedName
        }else{$name=PickProfile $League $old}
        $label=NewLabel $name $League
        $identities[$old]=[pscustomobject]@{name=$name;label=$label}
    }
    $source=$best[$name]
    # Collect scalar outputs in a new ordinary Object[]; PowerShell 5.1
    # otherwise emitted {"value":[...],"Count":6} in v0.1.4.
    $shaped=@(ShapeSkills $Fighter.skill $source.skill)
    if($shaped -isnot [array] -or $shaped.Length -ne 6){throw 'Skill shaping did not return six scalar values.'}
    foreach($k in $lookFields){$Fighter.$k=$source.$k}
    $Fighter.skill=$shaped;$Fighter.nameID=$label
    $Fighter.nameSoundFirst=-1;$Fighter.nameSoundMiddle=-1;$Fighter.nameSoundLast=-1
    $changes[$old]=$label
}
function AssertFighter($a,$b){
    if(!(ValidFighter $b)){throw 'Converted fighter does not contain a valid six-element skill array.'}
    if([string]$a.nameID -ceq $player){
        if((J $a) -cne (J $b)){throw 'Player record changed unexpectedly.'};return
    }
    if(@($a.PSObject.Properties).Count -ne @($b.PSObject.Properties).Count){throw 'Fighter record shape changed.'}
    if((SumSkills $a.skill) -ne (SumSkills $b.skill)){throw 'Skill budget changed unexpectedly.'}
    foreach($k in $a.PSObject.Properties.Name){if($allowedFields -notcontains $k -and (J $a.$k) -cne (J $b.$k)){throw "Unapproved fighter field changed: $k"}}
}
function CheckRefs($node){
    $kind=GetJsonKind $node
    if($kind -eq 'string'){
        if($changes.ContainsKey($node) -and $changes[$node] -cne $node){throw "Unexpected old name reference remains: $node. Career conversion stopped."}
        return
    }
    if($kind -eq 'array'){foreach($item in $node){CheckRefs $item};return}
    if($kind -eq 'object'){
        foreach($prop in $node.PSObject.Properties){
            if($changes.ContainsKey($prop.Name) -and $changes[$prop.Name] -cne $prop.Name){throw 'Unexpected old name used as a save key.'}
            CheckRefs $prop.Value
        }
    }
}
# An advanced first-week save may already contain tutorial/mail/story text.
# Never rename a ranked boxer referenced anywhere outside the ladders.
function Assert-AdvancedCareerReferences($Node,$Changes){
    $kind=GetJsonKind $Node
    if($kind -eq 'string'){
        foreach($oldName in $Changes.Keys){
            if($Changes[$oldName] -cne $oldName -and $Node.IndexOf([string]$oldName,[StringComparison]::OrdinalIgnoreCase) -ge 0){
                throw "A ranked boxer is referenced by existing career data: $oldName. No roster changes applied."
            }
        }
        return
    }
    if($kind -eq 'array'){
        foreach($item in $Node){Assert-AdvancedCareerReferences $item $Changes}
        return
    }
    if($kind -eq 'object'){
        foreach($prop in $Node.PSObject.Properties){
            Assert-AdvancedCareerReferences ([string]$prop.Name) $Changes
            Assert-AdvancedCareerReferences $prop.Value $Changes
        }
    }
}
function AssertWireFighters($Candidate){
    if(!(ValidFighter $Candidate.fighterPlayer) -or !(ValidFighter $Candidate.fighterOpponent)){
        throw 'Serialized save lacks a valid player or opponent skill array. Nothing was applied.'
    }
    foreach($k in @('proFighter','bkFighter')){
        if($Candidate.$k -isnot [array]){throw "Serialized $k is not an array. Nothing was applied."}
        foreach($f in $Candidate.$k){
            if(!(ValidFighter $f)){throw "Serialized $k fighter '$($f.nameID)' does not have a real six-element skill array. Nothing was applied."}
        }
    }
}
# Inspect underlying CLR types, not -is [PSCustomObject]. Windows
# PowerShell 5.1 can report a PSObject-decorated integer as PSCustomObject
# even though its base value is a number.
function GetJsonKind($Value){
    if($null -eq $Value){return 'null'}
    $type=$Value.GetType()
    if($type.IsArray){return 'array'}
    if($type -eq [string]){return 'string'}
    if($type -eq [bool]){return 'boolean'}
    $code=[int][System.Type]::GetTypeCode($type)
    if($code -ge 5 -and $code -le 15){return 'number'}
    if($type.FullName -eq 'System.Management.Automation.PSCustomObject'){return 'object'}
    throw "Unsupported JSON runtime type: $($type.FullName)"
}
function AssertJsonValues($Expected,$Actual,[string]$Where){
    $expectedKind=GetJsonKind $Expected
    $actualKind=GetJsonKind $Actual
    if($expectedKind -cne $actualKind){throw "JSON shape changed at ${Where}: expected $expectedKind, got $actualKind. Nothing was applied."}
    switch($expectedKind){
        'null' {return}
        'array' {
            if($Expected.Length -ne $Actual.Length){throw "JSON array length changed at $Where. Nothing was applied."}
            for($i=0;$i -lt $Expected.Length;$i++){
                AssertJsonValues $Expected[$i] $Actual[$i] "$Where[$i]"
            }
            return
        }
        'object' {
            if(@($Actual.PSObject.Properties).Count -ne @($Expected.PSObject.Properties).Count){throw "JSON object key count changed at $Where. Nothing was applied."}
            foreach($prop in $Expected.PSObject.Properties){
                if($Actual.PSObject.Properties.Name -cnotcontains $prop.Name){throw "JSON key missing at $Where.$($prop.Name). Nothing was applied."}
                AssertJsonValues $prop.Value ($Actual.($prop.Name)) "$Where.$($prop.Name)"
            }
            return
        }
        'number' {
            if([double]$Expected -ne [double]$Actual){throw "JSON number changed at $Where. Nothing was applied."}
            return
        }
        'string' {
            if([string]$Expected -cne [string]$Actual){throw "JSON string changed at $Where. Nothing was applied."}
            return
        }
        'boolean' {
            if([bool]$Expected -ne [bool]$Actual){throw "JSON boolean changed at $Where. Nothing was applied."}
            return
        }
        default {throw "Unexpected JSON type at $Where. Nothing was applied."}
    }
}
function CompleteCareerAttempt([string]$CandidateText,$ExpectedSave,[string]$SavePath,[string]$OriginalHash,[string]$GameRoot,[string]$ResultLabel,[int]$LegacyCount=0,[switch]$RawRefresh,[switch]$AllowShuffle,[string[]]$PreviousEliteTen,[int]$ProCount=0,[int]$BkCount=0,[int]$ElitePoolCount=0){
    $previewDir=Join-Path $script:ModRoot 'backups\career-preview'
    [void](New-Item -ItemType Directory -Path $previewDir -Force)
    $backupDir=Join-Path $script:ModRoot 'backups\career'
    [void](New-Item -ItemType Directory -Path $backupDir -Force)
    $preview=Join-Path $previewDir ([IO.Path]::GetFileNameWithoutExtension($savePath)+'-'+[Guid]::NewGuid().ToString('N')+'.json')
    [IO.File]::WriteAllText($preview,$CandidateText,(New-Object System.Text.UTF8Encoding($false)))
    $roundTrip=ReadJson $preview
    AssertWireFighters $roundTrip
    if($LegacyCount -gt 0){
        # The repair is a strict textual substitution, not a PowerShell
        # reserialization. Independently recompute it from the original
        # file and verify every character of the actual written preview.
        if((Hash $SavePath) -ne $OriginalHash){throw 'Original save changed during repair validation.'}
        $before=[IO.File]::ReadAllText($SavePath)
        $legacyMatches=[regex]::Matches($before,$script:legacySkillPattern)
        if($legacyMatches.Count -ne $LegacyCount){throw 'Legacy wrapper count changed during repair validation.'}
        $verified=[regex]::Replace($before,$script:legacySkillPattern,'$1$2')
        if($verified -cne $CandidateText -or [IO.File]::ReadAllText($preview) -cne $verified){throw 'Raw skill repair verification failed. Nothing was applied.'}
        Write-Host "Verified $LegacyCount exact skill wrapper replacements; every other character unchanged." -ForegroundColor Green
    }elseif($RawRefresh){
        # The caller already validated the two targeted records against the
        # original save and all untouched fields. Check exact preview bytes.
        if((Hash $SavePath) -ne $OriginalHash -or [IO.File]::ReadAllText($preview) -cne $CandidateText){
            throw 'Opponent refresh preview verification failed. Nothing was applied.'
        }
        Write-Host 'Verified exact opponent-only preview, preserved history and valid skill arrays.' -ForegroundColor Green
    }else{
        AssertJsonValues $ExpectedSave $roundTrip 'save'
    }
    if($RawRefresh){
        Show-Page 'Opponent Refresh'
        Show-Note "Next opponent: $($roundTrip.fighterOpponent.nameID)"
    }elseif($LegacyCount -gt 0){
        Show-Page 'Career Save Repair'
        Show-Note "Repaired $LegacyCount skill arrays. Fighter names and stats unchanged."
    }else{
        if($PreviousEliteTen.Count -eq 10){Show-Page 'Shuffled Career Fighters - Updated Elite Top Ten'}
        else{Show-Page 'Career Roster Preview - Elite Professional Top Ten'}
        $top=@($roundTrip.proFighter | Where-Object {$_.nameID -cne $roundTrip.fighterPlayer.nameID} | Select-Object -First 10)
        $lines=@()
        for($i=0;$i -lt $top.Count;$i++){
            $name=[string]$top[$i].nameID
            $tag=''
            if($PreviousEliteTen.Count -eq 10){
                if($PreviousEliteTen -notcontains $name){$tag=' *'}
                elseif($PreviousEliteTen[$i] -cne $name){$tag=' ^'}
            }
            $lines+=('{0,2}. {1}{2}' -f ($i+1),$name,$tag)
        }
        for($i=0;$i -lt 5;$i++){Write-Host ('  {0,-35} {1}' -f $lines[$i],$lines[$i+5]) -ForegroundColor White}
        if($PreviousEliteTen.Count -eq 10){Show-Note '* New fighter   ^ Moved rank'}
        Write-Host ''
        Show-Note "$($ProCount+$BkCount) ranked fighters ready: $ProCount professional + $BkCount bare-knuckle."
        Show-Note "$ElitePoolCount eligible elite profiles; shuffle changes the top ten before installation."
        if($roundTrip.activeDay -ne 0){
            Show-Note "Current opponent: $($roundTrip.fighterOpponent.nameID) (unchanged)."
            Show-Note "Career calendar preserved: week $($roundTrip.careerWeek), day $($roundTrip.activeDay)."
        }else{
            Show-Note "Opening opponent: $($roundTrip.fighterOpponent.nameID) (original skill budget preserved)."
        }
        Show-Note 'If the game generates a new amateur, use Prepare Early Amateur Fight.bat before fights 1-3.'
        if($PreviousEliteTen.Count -eq 0){
            Show-Note 'Real names and appearances; skill profiles balanced to existing rank budgets.'
            Show-Note 'Lower ranks, your boxer and starting skill points are preserved.'
        }
    }
    Write-Host ''
    if($RawRefresh){Show-Option '1' 'Apply Opponent Refresh' 'Save backed up automatically.'}
    elseif($LegacyCount -gt 0){Show-Option '1' 'Apply Career Repair' 'Save backed up automatically.'}
    else{Show-Option '1' 'Install Career Roster' 'Save backed up automatically.'}
    if($AllowShuffle){
        Show-Option '2' 'Shuffle Top Fighters' 'Display a new elite top ten below; repeat as often as you like.'
        Show-Option '0' 'Cancel'
        $confirm=Read-Choice 'Choose 1, 2 or 0 (Enter = cancel)' @('1','2','0','apply') '0'
        if($confirm -eq '2'){
            Remove-Item -LiteralPath $preview -Force
            $script:careerShuffleRequested=$true
            Show-Note 'Selected: Shuffle top fighters. Generating a fresh lineup...'
            return
        }
    }else{
        Show-Option '2' 'Cancel'
        $confirm=Read-Choice 'Choose 1 or 2 (Enter = cancel)' @('1','2','apply') '2'
    }
    if($confirm -in @('0','2')){Show-Note 'Original save left unchanged.';$script:careerCancelled=$true;return}
    if($RawRefresh){Show-Note 'Selected: Apply opponent refresh.'}
    elseif($LegacyCount -gt 0){Show-Note 'Selected: Apply career repair.'}
    else{Show-Note 'Selected: Install career roster.'}
    AssertGameClosed $GameRoot
    if((Hash $savePath) -ne $originalHash){throw 'Save changed during conversion. Close the game and try again.'}
    $backup=Join-Path $backupDir ($originalHash+'.json')
    if(!(Test-Path -LiteralPath $backup)){[IO.File]::Copy($savePath,$backup,$false)}
    if((Hash $backup) -ne $originalHash){throw 'Career backup hash mismatch.'}
    # Temporary files must share the save drive, even when Steam is on F: and the save is on C:.
    $tmp=$savePath+'.tae-tmp-'+[Guid]::NewGuid().ToString('N')
    $swap=$savePath+'.tae-swap-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::Copy($preview,$tmp,$false)
        $expected=Hash $preview
        if((Hash $tmp) -ne $expected -or (Hash $savePath) -ne $originalHash){throw 'Final save verification failed.'}
        # Journal exact original and converted hashes before changing the save.
        # Only normal enhanced-career installations qualify for automatic undo.
        if($AllowShuffle){
            $record=[pscustomobject]@{format=1;modVersion=$script:ModVersion;gameRoot=[IO.Path]::GetFullPath($GameRoot);path=[IO.Path]::GetFullPath($SavePath);originalSHA256=$OriginalHash;convertedSHA256=$expected;player=[string]$roundTrip.fighterPlayer.nameID}
            $recordPath=Join-Path $backupDir ('undo-'+[Guid]::NewGuid().ToString('N')+'.json')
            [IO.File]::WriteAllText($recordPath,(ConvertTo-Json -InputObject $record -Depth 4),(New-Object System.Text.UTF8Encoding($false)))
            $recordReadback=ReadJson $recordPath
            if($recordReadback.originalSHA256 -cne $OriginalHash -or $recordReadback.convertedSHA256 -cne $expected -or $recordReadback.path -cne $record.path -or $recordReadback.gameRoot -cne $record.gameRoot -or $recordReadback.format -ne 1){throw 'Undo record could not be verified. Career save unchanged.'}
        }
        AssertGameClosed $GameRoot
        if((Hash $savePath) -ne $originalHash){throw 'Career changed during final validation. Save unchanged.'}
        try{[IO.File]::Replace($tmp,$savePath,$swap)}
        catch{if(!(Test-Path -LiteralPath $savePath) -and (Test-Path -LiteralPath $swap)){[IO.File]::Move($swap,$savePath)};throw}
        if((Hash $savePath) -ne $expected){throw 'Unexpected save replacement verification error; keep all backups.'}
        if(Test-Path -LiteralPath $swap){try{Remove-Item -LiteralPath $swap -Force}catch{Write-Warning "Swap backup retained: $swap"}}
        $script:careerApplied=$true
        Show-Page 'Career Ready'
        if($RawRefresh){Show-OK 'Opponent refreshed.'}
        elseif($LegacyCount -gt 0){Show-OK 'Career save repaired.'}
        else{
            Show-OK 'Career roster installed successfully.'
            Show-OK "$($ProCount+$BkCount) ranked fighters updated: $ProCount professional + $BkCount bare-knuckle."
            Show-OK 'Real-fighter appearances and balanced ranked skill profiles applied.'
            Show-OK 'Elite top ten selected; your player and starting skill points unchanged.'
            Show-Note 'Use resources\Prepare Early Amateur Fight.bat to prepare newly generated opponents before the first three fights.'
            Show-OK 'Original career backed up; eligible unchanged saves can be reverted through setup.'
        }
        Show-Note ('Launch Bruisers and load '+[IO.Path]::GetFileName($savePath)+'.')
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
}
# Recover exactly the malformed PowerShell array wrapper created by v0.1.4
# without regenerating names, looks, records or skills. Only accept a fresh
# career with every non-player skill wrapped in the known legacy format.
function CheckAndRepairLegacy($Save,[string]$Player,[string]$SavePath,[string]$OriginalHash,[string]$GameRoot){
    $targets=@()
    foreach($k in @('proFighter','bkFighter')){
        if($Save.$k -isnot [array] -or $Save.$k.Length -lt 10 -or $Save.$k.Length -gt 200){throw "Unexpected $k roster length."}
        foreach($f in $Save.$k){
            if([string]$f.nameID -cne $Player){$targets+= $f}
        }
    }
    $targets+= $Save.fighterOpponent
    $wrapped=0
    foreach($f in $targets){
        $skill=$f.skill
        if($skill -is [array]){continue}
        if($skill -isnot [PSCustomObject] -or @($skill.PSObject.Properties).Count -ne 2 -or $skill.PSObject.Properties.Name -notcontains 'value' -or $skill.PSObject.Properties.Name -notcontains 'Count'){
            throw 'Unexpected skill data. This save is not a supported fresh career or v0.1.4 repair.'
        }
        if($skill.PSObject.Properties['Count'].Value -ne 6 -or $skill.value -isnot [array] -or $skill.value.Length -ne 6){throw 'Invalid legacy skill wrapper.'}
        foreach($v in $skill.value){
            if($null -eq $v -or $v -is [array] -or $v -is [PSCustomObject] -or $v -is [bool] -or $v -is [string]){throw 'Invalid legacy skill value.'}
            $n=[double]$v
            if([double]::IsNaN($n) -or [double]::IsInfinity($n) -or $n -lt 0 -or $n -gt 25){throw 'Invalid legacy skill value.'}
        }
        $wrapped++
    }
    if($wrapped -eq 0){return $false}
    if($wrapped -ne $targets.Count -or $wrapped -lt 60){throw 'Mixed or incomplete legacy wrappers. Stopped to avoid modifying an unrelated save.'}
    # The known v0.1.4 file has precisely one matching wrapper per converted
    # fighter. Replace just these token spans in the original JSON text;
    # every other character (including untouched game data) stays identical.
    $raw=[IO.File]::ReadAllText($SavePath)
    $pattern=$script:legacySkillPattern
    $matches=[regex]::Matches($raw,$pattern)
    if($matches.Count -ne $wrapped){throw 'Legacy wrapper text count mismatch. Nothing was applied.'}
    $candidate=[regex]::Replace($raw,$pattern,'$1$2')
    # Validate the actual corrected JSON, not an in-memory copy whose scalar
    # numbers might carry misleading PowerShell extended object properties.
    $corrected=ConvertFrom-Json -InputObject $candidate
    AssertWireFighters $corrected
    Write-Host "Detected and repaired $wrapped malformed v0.1.4 skill arrays in the preview." -ForegroundColor Green
    Write-Host 'Your existing real-boxer roster, looks and balanced skill values are unchanged.'
    CompleteCareerAttempt $candidate $corrected $SavePath $OriginalHash $GameRoot 'CAREER SAVE REPAIRED' $wrapped
    return $true
}

# Replace a single JSON field value in a known object fragment, retaining
# all the other bytes. No full-save reserialization for opponent refresh.
function SetJsonFieldLiteral([string]$Text,[string]$Key,[string]$Literal,[bool]$ArrayValue=$false){
    $valuePattern='"(?:\\.|[^"\\])*"|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?|true|false|null'
    if($ArrayValue){$valuePattern='\[[^\[\]{}]*\]'}
    $pattern='"'+[regex]::Escape($Key)+'"\s*:\s*(?<token>(?:'+$valuePattern+'))(?=\s*[,}])'
    $found=[regex]::Matches($Text,$pattern)
    if($found.Count -ne 1){throw "Unexpected JSON field occurrence: $Key. Nothing was applied."}
    $token=$found[0].Groups['token']
    return ($Text.Substring(0,$token.Index)+$Literal+$Text.Substring($token.Index+$token.Length))
}
function BaseCareerName([string]$Label){
    return ([regex]::Replace($Label,'\s+\((?:Pro|BK|Amateur)(?: [0-9]+)?\)$','','IgnoreCase'))
}
function Get-EarlyAmateurTemplate($Save){
    $names=@('Butterbean','Masayuki Ito','Victor Ortiz','Tony Bellew','Fabio Wardley','Joe Joyce','Dereck Chisora','Martin Bakole')
    $elite=(ReadJson (Join-Path $PSScriptRoot 'elite-fighters.json')).elite
    $used=@{}
    $used[(BaseCareerName ([string]$Save.fighterPlayer.nameID))]=$true
    foreach($bout in @($Save.fightLog)){if($null -ne $bout){$used[(BaseCareerName ([string]$bout.name))]=$true}}
    $roster=ReadRows (Join-Path $PSScriptRoot 'career-roster-default.json') 'customFighters'
    $index=@($Save.fightLog).Count
    for($n=0;$n -lt $names.Count;$n++){
        $name=$names[($index+$n)%$names.Count]
        if($elite -contains $name -or $used.ContainsKey($name)){continue}
        foreach($f in $roster){if([string]$f.nameID -ceq $name -and (ValidFighter $f)){return $f}}
    }
    throw 'No unused non-elite amateur profile was found.'
}
function InvokeAmateurRefresh($Save,[string]$SavePath,[string]$OriginalHash,[string]$GameRoot){
    Write-Host ''
    Show-Page 'Optional Amateur Refresh'
    foreach($key in @('hasOpponent','oppPulledOut','oppCampRollPending','promo','professionalStatus')){
        if($Save.PSObject.Properties.Name -notcontains $key){throw "Unsupported refresh save schema: $key."}
    }
    if((!$EarlyAmateurRefresh -and $Save.careerWeek -le 0) -or $Save.activeDay -ne 0 -or $Save.activeWeek -ne $Save.careerWeek -or $Save.wentPro -ne $false -or $Save.professionalStatus -ne 1 -or $Save.tournament.active -ne $false -or $Save.hasOpponent -ne $false -or $Save.oppPulledOut -ne $false -or $Save.oppCampRollPending -ne $false -or $null -eq $Save.promo -or $null -ne $Save.promo.bout -or $null -ne $Save.promo.press){
        throw 'Refresh supports an existing modded AMATEUR career at the beginning of a new bout week (internal day 0), outside tournaments or active bouts. No changes made.'
    }
    if($Save.fightLog -isnot [array] -or (!$EarlyAmateurRefresh -and $Save.fightLog.Length -lt 1) -or $Save.fightLog.Length -ne ([double]$Save.winsAmateur+[double]$Save.lossesAmateur+[double]$Save.drawsAmateur) -or $Save.winsBareknuckle -ne 0 -or $Save.lossesBareknuckle -ne 0 -or $Save.drawsBareknuckle -ne 0){
        throw 'Refresh requires a supported amateur fight history. Nothing was applied.'
    }
    if($EarlyAmateurRefresh -and $Save.fightLog.Length -gt 2){throw 'This tool is reserved for the first three amateur fights. No changes made.'}
    foreach($bout in $Save.fightLog){if($bout.league -ne 0){throw 'Only ordinary amateur bouts are supported by this refresh.'}}
    $player=[string]$Save.fighterPlayer.nameID
    if([string]::IsNullOrWhiteSpace($player) -or $player -cne [string]$Save.myName){throw 'Player identity not recognized.'}
    AssertWireFighters $Save
    $oldName=[string]$Save.fighterOpponent.nameID
    if($oldName -ceq $player -or $oldName -cne [string]$Save.oppWeightPlanName){throw 'Current opponent references are inconsistent. Nothing was applied.'}
    $profiles=ReadRows (Join-Path $PSScriptRoot 'career-identities.json') 'profiles'
    $canonical=@{}
    foreach($row in $profiles){$canonical[[string]$row.name]=$true}
    if($canonical.Count -lt 60){throw 'Included identity dictionary incomplete.'}
    if($canonical.ContainsKey((BaseCareerName $oldName))){
        Write-Host "$oldName is already a real boxer from the mod. No refresh needed." -ForegroundColor Green
        return
    }
    $totalReal=0
    foreach($k in @('proFighter','bkFighter')){
        $realCount=0;$playerRows=0
        foreach($f in $Save.$k){
            if([string]$f.nameID -ceq $player){$playerRows++;continue}
            if([string]$f.nameID -ieq $oldName){throw 'Current opponent is also in a ladder; this refresh cannot safely replace him.'}
            if($canonical.ContainsKey((BaseCareerName ([string]$f.nameID)))){$realCount++}
        }
        if($playerRows -ne 1 -or (!$EarlyAmateurRefresh -and $realCount -lt 30)){throw 'Refresh expects the previously installed real-boxer career ladders. Nothing was applied.'}
        $totalReal+=$realCount
    }
    if($totalReal -le 15){throw 'No existing real-boxer career roster detected. Install the career enhancement first.'}
    $used=@{}
    foreach($bout in $Save.fightLog){
        if([string]$bout.name -ieq $oldName){throw 'Current name is also in fight history; no automatic rename applied.'}
        $used[(BaseCareerName ([string]$bout.name))]=$true
    }
    $used[(BaseCareerName $player)]=$true
    # Rotate through the real profiles, starting with the lowest-priority
    # amateur templates. Do not assign someone already in the fight log.
    $source=$null
    if($Save.fightLog.Length -lt 3){
        $source=Get-EarlyAmateurTemplate $Save
        $name=[string]$source.nameID
    }else{
        $name=$null
        for($n=0;$n -lt $profiles.Count;$n++){
            $index=$profiles.Count-1-(($Save.fightLog.Length+$n)%$profiles.Count)
            $tryName=[string]$profiles[$index].name
            if(!$used.ContainsKey($tryName)){$name=$tryName;break}
        }
        if(!$name){throw 'All included opponents have appeared in this career; refresh stopped to avoid a duplicate.'}
        $roster=ReadRows (Join-Path $PSScriptRoot 'career-roster-default.json') 'customFighters'
        foreach($f in $roster){if([string]$f.nameID -ceq $name){$source=$f;break}}
    }
    $label="$name (Amateur)"
    if(!(ValidFighter $source)){throw 'Included appearance template missing or invalid.'}
    foreach($k in @('proFighter','bkFighter')){if(@($Save.$k | Where-Object {[string]$_.nameID -ieq $label}).Count -gt 0){throw 'Amateur label already exists in a ranked ladder; no changes made.'}}
    $raw=[IO.File]::ReadAllText($SavePath)
    # The old name must appear exactly in the two known current opponent
    # references, and nowhere in a past result, email, or story field.
    if([regex]::Matches($raw,[regex]::Escape($oldName),'IgnoreCase').Count -ne 2){throw 'Additional old opponent references found; refresh stopped to preserve career history.'}
    $oppPattern='"fighterOpponent"\s*:\s*(?<token>\{(?:[^{}"\\]|"(?:\\.|[^"\\])*")*\})'
    $oppMatches=[regex]::Matches($raw,$oppPattern)
    if($oppMatches.Count -ne 1){throw 'Could not isolate the current opponent object safely.'}
    $token=$oppMatches[0].Groups['token']
    $fragment=$token.Value
    # All approved changes are confined to the existing opponent record.
    $fragment=SetJsonFieldLiteral $fragment 'nameID' (J $label)
    foreach($k in $lookFields){$fragment=SetJsonFieldLiteral $fragment $k (J ($source.$k))}
    foreach($k in @('nameSoundFirst','nameSoundMiddle','nameSoundLast')){$fragment=SetJsonFieldLiteral $fragment $k '-1'}
    $shaped=@(ShapeSkills $Save.fighterOpponent.skill $source.skill)
    if($shaped.Length -ne 6){throw 'Skill shaping failed.'}
    $skillTokens=@()
    foreach($v in $shaped){$skillTokens+= ([double]$v).ToString('0.0',[Globalization.CultureInfo]::InvariantCulture)}
    $skillLiteral='['+($skillTokens -join ',')+']'
    $fragment=SetJsonFieldLiteral $fragment 'skill' $skillLiteral $true
    $candidate=$raw.Substring(0,$token.Index)+$fragment+$raw.Substring($token.Index+$token.Length)
    $candidate=SetJsonFieldLiteral $candidate 'oppWeightPlanName' (J $label)
    if([regex]::Matches($candidate,[regex]::Escape($oldName),'IgnoreCase').Count -ne 0){throw 'An old opponent reference remains.'}
    $corrected=ConvertFrom-Json -InputObject $candidate
    AssertWireFighters $corrected
    # Verify every unaffected top-level field, both ladders, player record
    # and complete prior fight history before offering the atomic replacement.
    foreach($prop in $Save.PSObject.Properties){
        if($prop.Name -notin @('fighterOpponent','oppWeightPlanName') -and (J $prop.Value) -cne (J ($corrected.($prop.Name)))){throw "Unexpected career progress change: $($prop.Name)"}
    }
    if([string]$corrected.fighterOpponent.nameID -cne $label -or [string]$corrected.oppWeightPlanName -cne $label){throw 'Opponent rename did not verify.'}
    AssertFighter $Save.fighterOpponent $corrected.fighterOpponent
    foreach($k in $lookFields){
        if((J ($corrected.fighterOpponent.$k)) -cne (J ($source.$k))){throw "Unexpected refreshed appearance value: $k"}
    }
    Write-Host "Next opponent: $oldName -> $label" -ForegroundColor Green
    Write-Host "Previous fights preserved: $($Save.fightLog.Length); player, rankings, weight, opponent skill budget and career progress unchanged."
    CompleteCareerAttempt $candidate $corrected $SavePath $OriginalHash $GameRoot 'AMATEUR OPPONENT REFRESHED' 0 -RawRefresh
}

function Get-CareerSlots([string]$SaveDir){
    if(Test-Path -LiteralPath $SaveDir -PathType Container){
        Get-ChildItem -LiteralPath $SaveDir -Filter 'slot_*.json' -File |
            Where-Object {$_.Name -match '^slot_[0-9]+\.json$'} |
            Sort-Object -Property LastWriteTime -Descending
    }
}
function SelectCareerSave([string]$SaveDir,[string]$GameRoot){
    $slots=@(Get-CareerSlots $SaveDir)
    Show-Page 'Choose Career Save'
    if(!$EarlyAmateurRefresh){Show-Option '1' 'Create A New Career'}
    for($i=0;$i -lt $slots.Count;$i++){
        $slot=$slots[$i]
        Show-Option ([string]($i+2)) ("Use "+$slot.Name+"  ("+$slot.LastWriteTime.ToString('MMM d, HH:mm')+")")
    }
    Show-Option '0' 'Cancel'
    $options=@('0');if(!$EarlyAmateurRefresh){$options+= '1'}
    for($i=0;$i -lt $slots.Count;$i++){$options+=[string]($i+2)}
    $default='1';if($EarlyAmateurRefresh){$default='0'};if($slots.Count -eq 1){$default='2'}
    $choice=Read-Choice "Choose (Enter = $default)" $options $default
    if($choice -eq '0'){return $null}
    if($choice -ne '1'){
        $selectedSlot=$slots[([int]$choice)-2]
        Show-Note ('Selected: '+$selectedSlot.Name)
        return $selectedSlot.FullName
    }
    Show-Note 'Selected: Create a new career.'

    # Only a genuinely new slot is auto-selected. If more than one changed,
    # allow the player to explicitly select the correct one.
    $before=@{}
    foreach($slot in $slots){$before[$slot.FullName]=($slot.LastWriteTimeUtc.Ticks.ToString()+':'+$slot.Length)}
    Show-Page 'Create A New Career'
    Write-Host '  1. Leave this window open and launch Bruisers from Steam.'
    Write-Host '  2. Start a new career in an empty slot.'
    Show-Note 'Use MY ROSTER to verify an already-real-boxer roster, or RANDOM ROSTER for the optional enhanced conversion.'
    Write-Host '  3. Set your boxer name and appearance; spend ALL starting skill points.'
    Write-Host '  4. Back out to the main menu to save your career, then close Bruisers.'
    Show-Note 'For best compatibility, save before advancing a day or fighting. Eligible first-week pre-fight saves are also supported.'
    $ready=Read-Choice 'Press Enter when ready (0 = cancel)' @('1','0') '1'
    if($ready -eq '0'){return $null}
    while($true){
        try{AssertGameClosed $GameRoot}catch{
            Write-Warning 'Close Bruisers completely before continuing.'
            $ready=Read-Choice 'Press Enter when closed (0 = cancel)' @('1','0') '1'
            if($ready -eq '0'){return $null}
            continue
        }
        $latest=@(Get-CareerSlots $SaveDir)
        $newSlots=@($latest | Where-Object {!$before.ContainsKey($_.FullName)})
        $changed=@($latest | Where-Object {
            $stamp=$_.LastWriteTimeUtc.Ticks.ToString()+':'+$_.Length
            !$before.ContainsKey($_.FullName) -or $before[$_.FullName] -ne $stamp
        })
        if($newSlots.Count -eq 1 -and $changed.Count -eq 1){Show-OK ('New career found: '+$newSlots[0].Name);return $newSlots[0].FullName}
        if($changed.Count -gt 0){
            Show-Page 'Choose Your New Career Save'
            $choices=@('0')
            for($i=0;$i -lt $changed.Count;$i++){
                $key=[string]($i+1);$choices+=$key
                Show-Option $key $changed[$i].Name
            }
            Show-Option '0' 'Cancel'
            $selected=Read-Choice 'Choose your new slot (Enter = cancel)' $choices '0'
            if($selected -eq '0'){return $null}
            return $changed[([int]$selected)-1].FullName
        }
        Write-Warning 'No new career save found. Back out to the main menu to save your boxer, then close the game.'
        $ready=Read-Choice 'Press Enter when ready (0 = cancel)' @('1','0') '1'
        if($ready -eq '0'){return $null}
    }
}
# Shuffle ten unique elite identities. If possible, guarantee a boxer not
# present in the previous ten appears in the new top five; if the external
# roster has exactly ten eligible identities, at least one rank 6-10 moves up.
function Get-ShuffledEliteTen([string[]]$Pool,[string[]]$Previous){
    if($Pool.Count -lt 10 -or $Previous.Count -ne 10){throw 'Invalid elite lineup.'}
    $next=@(Get-Random -InputObject $Pool -Count 10)
    $outside=@($Pool | Where-Object {$Previous -notcontains $_})
    $newTop=@($next[0..4] | Where-Object {$Previous -notcontains $_})
    if($outside.Count -gt 0 -and $newTop.Count -eq 0){
        $other=-1
        for($i=5;$i -lt 10;$i++){if($Previous -notcontains $next[$i]){$other=$i;break}}
        if($other -ge 5){$temp=$next[0];$next[0]=$next[$other];$next[$other]=$temp}
        else{$next[0]=Get-Random -InputObject $outside}
    }elseif($outside.Count -eq 0){
        $oldTop=@($Previous[0..4])
        if(@($next[0..4] | Where-Object {$oldTop -notcontains $_}).Count -eq 0){
            $temp=$next[0];$next[0]=$next[5];$next[5]=$temp
        }
    }
    if($next.Count -ne 10 -or @($next | Select-Object -Unique).Count -ne 10){throw 'Duplicate elite boxer in shuffle.'}
    foreach($name in $next){[string]$name}
}
function InvokeCareerAttempt {
    if([string]::IsNullOrWhiteSpace($GameRoot)){$GameRoot=[IO.Path]::GetFullPath((Join-Path $script:ModRoot '..\..'))}
    else{$GameRoot=[IO.Path]::GetFullPath($GameRoot)}
    $saveDir=Join-Path $env:LOCALAPPDATA 'new_boxing_game_0_1\savedata'
    if([string]::IsNullOrWhiteSpace($SaveFile)){$savePath=SelectCareerSave $saveDir $GameRoot}
    else{$savePath=[IO.Path]::GetFullPath($SaveFile)}
    if(!$savePath){$script:careerCancelled=$true;return}
    AssertGameClosed $GameRoot
    if([IO.Path]::GetFileName($savePath) -notmatch '^slot_[0-9]+\.json$'){throw 'Select slot_N.json, not the metadata or settings file.'}
    $originalHash=Hash $savePath
    $baseline=ReadJson $savePath;$save=ReadJson $savePath
    foreach($required in @('careerWeek','activeWeek','activeYear','activeDay','newPlayer','tutorial','tournament','myName','fighterPlayer','fighterOpponent','proFighter','bkFighter','fightLog','oppWeightPlanName','winsAmateur','lossesAmateur','drawsAmateur','winsBareknuckle','lossesBareknuckle','drawsBareknuckle','wentPro')){
        if($save.PSObject.Properties.Name -notcontains $required){throw "Unsupported save schema: $required missing."}
    }
    if($null -eq $save.tutorial -or $null -eq $save.tournament -or $null -eq $save.fighterPlayer){throw 'Unsupported tutorial or player state.'}
    $logCount=0
    if($null -ne $save.fightLog){$logCount=@($save.fightLog).Count}
    if($EarlyAmateurRefresh){InvokeAmateurRefresh $save $savePath $originalHash $GameRoot;return}
    if($save.careerWeek -gt 0 -or $logCount -gt 0){
        if($LegacyRefresh){InvokeAmateurRefresh $save $savePath $originalHash $GameRoot;return}
        throw 'This career is beyond the supported first-week pre-fight stage. Your existing progress is safe.'

    }

    # Fresh installations begin on internal day 4, before the introductory
    # tutorial and before the player is added to the two ladder arrays.
    # Returning players begin at internal day 0 with their player rows.
    $introStart=($save.newPlayer -eq $true -and $save.activeDay -in @(0,4) -and $save.tutorial.progress -eq 0 -and $save.tutorial.showIntro -eq $false)
    $normalStart=($save.activeDay -eq 0)
    # v0.6.3: allow a saved first-week career
    # after advancing days, but only before any recorded player fight.
    # Never replace an active opponent, reset the calendar, or relax the
    # existing fight-history, tournament, identity and reference safeguards.
    $advancedPreFightStart=(
        (GetJsonKind $save.activeDay) -eq 'number' -and
        $save.activeDay -in @(1,2,3,4,5,6) -and
        $save.fightLog -is [array] -and
        $save.fightLog.Length -eq 0 -and
        $save.tournament.active -is [bool] -and $save.tournament.active -eq $false -and
        $save.wentPro -is [bool] -and $save.wentPro -eq $false -and
        (GetJsonKind $save.professionalStatus) -eq 'number' -and
        $save.professionalStatus -eq 1 -and
        $save.hasOpponent -is [bool] -and $save.hasOpponent -eq $false -and
        $save.oppCampRollPending -is [bool] -and $save.oppCampRollPending -eq $false -and
        $save.tournament.bracketPending -is [bool] -and $save.tournament.bracketPending -eq $false -and
        $save.tournament.awardPending -is [bool] -and $save.tournament.awardPending -eq $false
    )
    $recordFields=@('wins','losses','draws','fightsCount')
    $playerHasFought=$false
    foreach($k in $recordFields){
        if($save.fighterPlayer.PSObject.Properties.Name -notcontains $k){throw "Missing player fight record: $k"}
        if($save.fighterPlayer.$k -ne 0){$playerHasFought=$true}
    }
    $careerHasFought=$false
    foreach($k in @('winsAmateur','lossesAmateur','drawsAmateur','winsBareknuckle','lossesBareknuckle','drawsBareknuckle')){
        if($save.$k -ne 0){$careerHasFought=$true}
    }
    if($save.careerWeek -ne 0 -or $save.activeWeek -ne 0 -or $save.activeYear -ne 0 -or (!$introStart -and !$normalStart -and !$advancedPreFightStart) -or $logCount -ne 0 -or $playerHasFought -or $careerHasFought -or $save.tournament.active -ne $false -or $save.wentPro -ne $false){
        throw "Not an eligible pre-fight career (week $($save.careerWeek), day $($save.activeDay), fights $($save.fighterPlayer.fightsCount)). Use a first-week Random Roster save with no fights, active bout or tournament. Your original save was not changed."
    }
    $player=[string]$save.fighterPlayer.nameID
    if([string]::IsNullOrWhiteSpace($player) -or $player -cne [string]$save.myName){throw 'Player identity not safely recognized. Finish naming your boxer and save again.'}

    if($save.PSObject.Properties.Name -contains 'skillPoints'){
        try{$remaining=[double]$save.skillPoints}catch{throw 'Unsupported starting skill-point value.'}
        if($null -eq $save.skillPoints -or [double]::IsNaN($remaining) -or [double]::IsInfinity($remaining) -or $remaining -lt 0){throw 'Unsupported starting skill-point value.'}
        if($remaining -gt 0){
            throw "Your boxer still has $remaining unspent starting skill point(s). Open the career, complete the starting skill points, back out to the main menu to save without fighting or advancing a day, close the game, return to this window, and choose Retry."
        }
    }else{
        Write-Warning 'Starting skill points could not be checked on this save. Confirm yourself that you finished all starting skill points.'
    }

    # Historical malformed-save repair remains restricted to the original
    # fresh-start states. Advanced saves must have valid fighter arrays.
    if(($introStart -or $normalStart) -and (CheckAndRepairLegacy $save $player $savePath $originalHash $GameRoot)){return}
    if($advancedPreFightStart -and !$introStart -and !$normalStart){
        foreach($k in @('careerWeek','activeWeek','activeYear','winsAmateur','lossesAmateur','drawsAmateur','winsBareknuckle','lossesBareknuckle','drawsBareknuckle')){
            if((GetJsonKind $save.$k) -ne 'number' -or $save.$k -ne 0){throw "Unsupported pre-fight counter: $k. Save unchanged."}
        }
        foreach($k in $recordFields){
            if((GetJsonKind $save.fighterPlayer.$k) -ne 'number' -or $save.fighterPlayer.$k -ne 0){throw "Unsupported pre-fight player record: $k. Save unchanged."}
        }
        AssertWireFighters $save
        Show-OK "First-week pre-fight eligibility passed (day $($save.activeDay)). Your calendar and current opponent will be preserved."
    }
    $ladderPlayerCounts=@()
    foreach($k in @('proFighter','bkFighter')){
        if(@($save.$k).Count -lt 10 -or @($save.$k).Count -gt 200){throw "Unexpected $k roster length."}
        $playerRows=0;$seen=@{}
        foreach($f in $save.$k){
            if(!(ValidFighter $f)){throw "Unsupported fighter record in $k."}
            if($seen.ContainsKey([string]$f.nameID)){throw "Duplicate name in $k; cannot safely update references."}
            $seen[[string]$f.nameID]=$true
            if([string]$f.nameID -ceq $player){$playerRows++}
        }
        if($playerRows -gt 1 -or (!$introStart -and $playerRows -ne 1)){throw "Player row not safely recognized in $k."}
        $ladderPlayerCounts+= $playerRows
    }
    if($ladderPlayerCounts[0] -ne $ladderPlayerCounts[1]){throw 'Inconsistent player membership in the two ladders.'}
    if(!(ValidFighter $save.fighterOpponent) -or [string]$save.fighterOpponent.nameID -ceq $player){throw 'Current opponent record not safely recognized.'}
    $profiles=ReadRows (Join-Path $PSScriptRoot 'career-identities.json') 'profiles'
    $alias=@{};$canonicalNames=@{}
    foreach($profileRow in $profiles){
        $canonical=[string]$profileRow.name
        if([string]::IsNullOrWhiteSpace($canonical) -or $canonicalNames.ContainsKey($canonical) -or $null -eq $profileRow.aliases){
            throw 'Invalid or duplicate identity in included name dictionary. Re-extract the complete mod archive.'
        }
        $canonicalNames[$canonical]=$true
        foreach($a in (@($canonical)+@($profileRow.aliases))){
            $key=[string]$a
            if([string]::IsNullOrWhiteSpace($key)){throw 'Missing boxer alias in included dictionary.'}
            if($alias.ContainsKey($key) -and $alias[$key] -cne $canonical){throw "Conflicting boxer alias: $key"}
            $alias[$key]=$canonical
        }
    }
    if($canonicalNames.Count -lt 60){throw 'Included boxer identity dictionary is incomplete. Re-extract the full archive.'}
    # Detect an existing real-boxer roster before preparing any conversion.
    # Count the actual saved ranked entries, including league-suffixed labels,
    # excluding the player's own boxer. Detection is read-only.
    $recognizedCounts=@{}
    foreach($k in @('proFighter','bkFighter')){
        $recognizedCounts[$k]=0
        foreach($f in $save.$k){
            $label=[string]$f.nameID
            if($label -cne $player -and ($alias.ContainsKey($label) -or $alias.ContainsKey((BaseCareerName $label)))){
                $recognizedCounts[$k]++
            }
        }
    }
    $recognized=$recognizedCounts['proFighter']+$recognizedCounts['bkFighter']
    if($recognized -gt 15){
        # Keep the old double-conversion safeguard, but treat a valid existing
        # real roster as a successful verification, not an installation error.
        AssertWireFighters $save
        AssertGameClosed $GameRoot
        if((Hash $savePath) -ne $originalHash){throw 'Career save changed during verification. Close the game and try again.'}
        Show-Page 'Career Roster Verified'
        Show-OK 'Real-boxer roster already present. No reinstall needed.'
        Show-OK "$recognized recognized ranked entries: $($recognizedCounts['proFighter']) professional + $($recognizedCounts['bkFighter']) bare-knuckle."
        Show-OK 'Fighter records validated. Your career save is unchanged.'
        Show-Note 'This confirms the existing real-boxer roster, not a new 89-fighter conversion.'
        Show-Note 'For the optional balanced roster and elite shuffle, use a separate eligible first-week Random Roster career.'
        Show-Note ('Setup complete. Launch Bruisers and load '+[IO.Path]::GetFileName($savePath)+'.')
        $script:careerApplied=$true
        return
    }
    # The default source is a compact set of appearance/skill profiles derived
    # from Tae's supplied real-name roster. No save or full game roster included.
    if(!$UseCustomRoster){
        $rosterPath=Join-Path $PSScriptRoot 'career-roster-default.json'
        if(!(Test-Path -LiteralPath $rosterPath -PathType Leaf)){throw 'Included roster missing. Re-extract the complete mod ZIP.'}
    }else{
        $rosterPath=PickFile 'Select your full exported roster JSON' $gameRoot 'Roster JSON (*.json)|*.json'
        if(!$rosterPath){$script:careerCancelled=$true;return}
    }
    Show-Note 'Preparing real fighters...'
    if([IO.Path]::GetFullPath($rosterPath) -eq [IO.Path]::GetFullPath($savePath)){throw 'The roster source must be a roster export, not the career save.'}
    $roster=ReadRows $rosterPath 'customFighters'
    $best=@{};$validCount=0;$matchedCount=0
    foreach($f in $roster){
        if(!(ValidFighter $f)){continue}
        $validCount++
        $id=[string]$f.nameID
        if(!$alias.ContainsKey($id)){continue}
        $matchedCount++
        $name=$alias[$id]
        if(!$best.ContainsKey($name) -or (SumSkills $f.skill) -gt (SumSkills ($best[$name].skill))){$best[$name]=$f}
    }
    $pool=@()
    foreach($profileRow in $profiles){
        if($best.ContainsKey([string]$profileRow.name)){$pool+= [string]$profileRow.name}
    }
    if(!$UseCustomRoster -and ($pool.Count -ne $canonicalNames.Count -or $validCount -ne $roster.Count -or $matchedCount -ne $roster.Count)){
        throw 'Included roster did not pass validation. Re-extract the complete mod ZIP and retry. No export is required.'
    }
    if($pool.Count -lt 60){throw "Only $($pool.Count) recognized real boxer identities. Select a FULL roster export or run normal career setup."}

    $eliteConfig=ReadJson (Join-Path $PSScriptRoot 'elite-fighters.json')
    $elitePool=@($eliteConfig.elite | Where-Object {$best.ContainsKey([string]$_) -and [string]$_ -ine $player -and [string]$_ -ine [string]$save.fighterOpponent.nameID} | Select-Object -Unique)
    if($elitePool.Count -lt 10){throw 'Roster source lacks ten eligible elite boxers. Retry with the included roster.'}
    $eliteTen=@($elitePool | Select-Object -First 10)
    $previousEliteTen=@()
    # Each shuffle starts from the unchanged original save and rebuilds the
    # complete candidate, preventing cumulative appearance/skill changes.
    while($true){
        $script:careerShuffleRequested=$false
        if((Hash $savePath) -ne $originalHash){throw 'Original save changed. Retry using the correct closed career.'}
        $save=ReadJson $savePath
        # Original baseline and profile dictionary remain unchanged.
        # An organic progression: keep the generated amateur opponent and the
        # entry-level portion of each ranked ladder. Seed the higher ranks once.
        # With the standard 60 NPC rows per ladder: 50 professional, 39 BK.
        $proNPC=@($save.proFighter | Where-Object {[string]$_.nameID -cne $player})
        $bkNPC=@($save.bkFighter | Where-Object {[string]$_.nameID -cne $player})
        $proTarget=[int][math]::Min(50,[math]::Floor($proNPC.Count*5.0/6.0))
        $bkTarget=[int][math]::Min(39,[math]::Floor($bkNPC.Count*65.0/100.0))
        if($proTarget -lt 10 -or $bkTarget -lt 1){throw 'Career ladder too small for the elite top ten and mixed roster.'}
        for($i=0;$i -lt 10;$i++){
            if($proNPC[$i].PSObject.Properties.Name -notcontains 'ranking' -or $proNPC[$i].ranking -ne $i){throw 'Unexpected professional ranking order. Nothing was applied.'}
        }
        $usedLabels=@{};$usedLabels[$player]=$true;$usedLabels[[string]$save.fighterOpponent.nameID]=$true
        $usedCanonical=@{};$identities=@{};$changes=@{};$script:repeatIndex=0
        for($i=$proTarget;$i -lt $proNPC.Count;$i++){$usedLabels[[string]$proNPC[$i].nameID]=$true}
        for($i=$bkTarget;$i -lt $bkNPC.Count;$i++){$usedLabels[[string]$bkNPC[$i].nameID]=$true}
        for($i=0;$i -lt $proTarget;$i++){
            if($i -lt 10){ApplyFighter $proNPC[$i] 'Pro' $eliteTen[$i]}
            else{ApplyFighter $proNPC[$i] 'Pro'}
        }
        for($i=0;$i -lt 10;$i++){
            if([string]$proNPC[$i].nameID -cne [string]$eliteTen[$i]){throw 'Elite top ten label collision. Choose a different lineup or player name; nothing was applied.'}
        }
        for($i=0;$i -lt $bkTarget;$i++){ApplyFighter $bkNPC[$i] 'BK'}
        if($changes.ContainsKey([string]$save.oppWeightPlanName)){throw 'Current amateur opponent overlaps a ranked fighter. No changes applied.'}
        $openingApplied=$false
        $oldOpening=[string]$save.fighterOpponent.nameID
        # A day-4 intro placeholder can be replaced by the game later. Only
        # seed a generated, consistently referenced day-0 opponent.
        if($save.activeDay -eq 0 -and $save.hasOpponent -eq $false -and $oldOpening -ceq [string]$save.oppWeightPlanName -and !$changes.ContainsKey($oldOpening) -and !$alias.ContainsKey((BaseCareerName $oldOpening))){
            $rawOriginal=[IO.File]::ReadAllText($savePath)
            if([regex]::Matches($rawOriginal,[regex]::Escape($oldOpening),'IgnoreCase').Count -eq 2){
                $source=Get-EarlyAmateurTemplate $save
                $label=([string]$source.nameID)+' (Amateur)'
                if(!$usedLabels.ContainsKey($label)){
                    $shaped=@(ShapeSkills $save.fighterOpponent.skill $source.skill)
                    if($shaped.Length -ne 6){throw 'Opening amateur skill shaping failed.'}
                    foreach($k in $lookFields){$save.fighterOpponent.$k=$source.$k}
                    $save.fighterOpponent.skill=$shaped
                    $save.fighterOpponent.nameID=$label
                    $save.fighterOpponent.nameSoundFirst=-1;$save.fighterOpponent.nameSoundMiddle=-1;$save.fighterOpponent.nameSoundLast=-1
                    $save.oppWeightPlanName=$label
                    $changes[$oldOpening]=$label
                    $openingApplied=$true
                }
            }
        }

        # Validate that all other gameplay, player, records and non-appearance fields are unchanged.
        foreach($k in $baseline.PSObject.Properties.Name){
            if($k -notin @('proFighter','bkFighter','fighterOpponent','oppWeightPlanName') -and (J $baseline.$k) -cne (J $save.$k)){throw "Unexpected save field changed: $k"}
        }
        foreach($k in @('proFighter','bkFighter')){
            if(@($baseline.$k).Count -ne @($save.$k).Count){throw 'Roster length changed.'}
            $seen=@{}
            for($i=0;$i -lt @($save.$k).Count;$i++){
                $a=($baseline.$k)[$i];$b=($save.$k)[$i]
                AssertFighter $a $b
                if($seen.ContainsKey([string]$b.nameID)){throw 'Duplicate output name.'}
                $seen[[string]$b.nameID]=$true
            }
        }
        AssertFighter $baseline.fighterOpponent $save.fighterOpponent
        if($openingApplied){
            if([string]$save.fighterOpponent.nameID -cne [string]$save.oppWeightPlanName -or [string]$save.fighterOpponent.nameID -cne $label){throw 'Opening amateur references failed validation.'}
            foreach($k in $lookFields){if((J ($save.fighterOpponent.$k)) -cne (J ($source.$k))){throw 'Opening amateur appearance validation failed.'}}
        }elseif((J $baseline.fighterOpponent) -cne (J $save.fighterOpponent) -or (J $baseline.oppWeightPlanName) -cne (J $save.oppWeightPlanName)){throw 'Opening amateur data changed unexpectedly.'}
        foreach($k in @('proFighter','bkFighter')){
            for($i=0;$i -lt @($baseline.$k).Count;$i++){
                $before=($baseline.$k)[$i];$after=($save.$k)[$i]
                if(!$changes.ContainsKey([string]$before.nameID) -and (J $before) -cne (J $after)){throw 'An intentionally retained lower-ranked boxer changed.'}
            }
        }
        if($advancedPreFightStart -and !$introStart -and !$normalStart){
            foreach($prop in $baseline.PSObject.Properties){
                if($prop.Name -notin @('proFighter','bkFighter')){
                    Assert-AdvancedCareerReferences ([string]$prop.Name) $changes
                    Assert-AdvancedCareerReferences $prop.Value $changes
                }
            }
        }
        CheckRefs $save
        if($previousEliteTen.Count -eq 0){Show-OK "Verified $($proTarget+$bkTarget) ranked conversions; player stats and fighter skill budgets unchanged."}
        $wire=J $save
        # Defensive fix for Windows PowerShell's known array-wrapper serialization.
        # The subsequent parsed-wire validation tests all six values and every
        # other field, so no malformed save can pass just by matching a regex.
        $wire=[regex]::Replace($wire,$script:legacySkillPattern,'$1$2')
        CompleteCareerAttempt $wire $save $savePath $originalHash $GameRoot 'CAREER MOD APPLIED' -AllowShuffle -PreviousEliteTen $previousEliteTen -ProCount $proTarget -BkCount $bkTarget -ElitePoolCount $elitePool.Count
        if(!$script:careerShuffleRequested){return}
        $previousEliteTen=@($eliteTen)
        $eliteTen=@(Get-ShuffledEliteTen $elitePool $previousEliteTen)
    }

}
if($FunctionsOnly){return}
# Retry in the same console. Re-read the save, identity dictionary and selected
# roster for each attempt; no partial in-memory conversion carries forward.
while($true){
    $script:careerApplied=$false
    $script:careerCancelled=$false
    $script:careerShuffleRequested=$false
    $attemptFailed=$false
    try {
        InvokeCareerAttempt
        if($script:careerApplied -or $script:careerCancelled){exit 0}
    }catch{
        $attemptFailed=$true
        Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red
    }
    if(!$attemptFailed){exit 0}
    Write-Host ''
    Show-Option '1' 'Retry'
    Show-Option '0' 'Finish'
    $retry=Read-Choice 'Choose 1 or 0 (Enter = finish)' @('1','0') '0'
    if($retry -eq '0'){exit 1}
}
