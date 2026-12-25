# Console-only creator; the same schema, guide and atomic writer as the GUI.
param([string]$InstallRoot,[switch]$FunctionsOnly)
$ErrorActionPreference='Stop'
function ConvertTo-CmdCreatorNumber([string]$Text,[double]$Min,[double]$Max,[int]$Decimals){
    $value=0.0
    if(![double]::TryParse($Text,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$value)){throw 'Enter a number using a period as the decimal separator.'}
    if([double]::IsNaN($value) -or [double]::IsInfinity($value) -or $value -lt $Min -or $value -gt $Max){throw "Enter a number from $Min to $Max."}
    if([math]::Abs($value-[math]::Round($value,$Decimals)) -gt 0.00000001){throw "Use at most $Decimals decimal places."}
    return $value
}
function Get-CmdCreatorDisplay($Row,[string]$Key,$Guide){
    $value=$Row.$Key
    $entry=@($Guide.choices.$Key | Where-Object {$null -ne $_ -and $_.id -eq $value})
    if($entry.Count -eq 1){return ('{0} - {1}' -f $value,$entry[0].label)}
    if($Key -eq 'height'){
        $inches=[int][math]::Round(68.0+11.0*(([double]$value+0.1)/0.3),[System.MidpointRounding]::AwayFromZero)
        return ('{0} ({1} ft {2} in)' -f $value,[int][math]::Floor($inches/12),($inches%12))
    }
    return [string]$value
}
function Read-CmdCreatorValue([string]$Label,[double]$Current,[double]$Min,[double]$Max,[int]$Decimals,[string]$Help,$Choices){
    if($Help){Write-Host ('  '+$Help) -ForegroundColor Gray}
    foreach($choice in @($Choices)){
        if($null -eq $choice){continue}
        $suffix=''
        if($choice.rgb){$suffix=' ('+$choice.rgb+')'}
        Write-Host ('    {0}: {1}{2}' -f $choice.id,$choice.label,$suffix) -ForegroundColor Gray
    }
    $default=$Current.ToString([Globalization.CultureInfo]::InvariantCulture)
    while($true){
        $answer=(Read-Host ("  $Label [$default] (Enter = keep, Q = cancel section)")).Trim()
        if($answer -ieq 'Q'){return $null}
        if(!$answer){return $Current}
        try{return (ConvertTo-CmdCreatorNumber $answer $Min $Max $Decimals)}catch{Write-Host ('  '+$_.Exception.Message) -ForegroundColor Yellow}
    }
}
function New-CmdCreatorDuplicate($Source){
    $row=Get-CreatorTemplate
    $copy=Copy-CreatorRow $Source
    foreach($key in @(Get-CreatorEditableKeys)){$row.$key=$copy.$key}
    $name=[string]$copy.nameID
    if($name.Length -gt 74){$name=$name.Substring(0,74)}
    $row.nameID=$name+' Copy'
    return $row
}
function Read-CmdCreatorName($Row,[string]$Folder,$Protected){
    while($true){
        $suggested=[string]$Row.nameID
        $name=(Read-Host "  Fighter name [$suggested] (Q = cancel)").Trim()
        if($name -ieq 'Q'){return $false}
        if(!$name){$name=$suggested}
        try{
            if(!$name -or $name.Length -gt 80 -or $name -match '[\x00-\x1F\x7F]'){throw 'Enter a name between 1 and 80 characters.'}
            if($Protected.ContainsKey($name)){throw 'This is a protected base fighter. Use a distinct custom name.'}
            if(@(Get-CreatorInventory $Folder | Where-Object {$_.row.nameID -ieq $name}).Count -gt 0){throw 'A profile with this name already exists.'}
            $stem=Get-CreatorFilenameStem $name
            if(Test-Path -LiteralPath (Join-Path $Folder ($stem+'.json'))){throw 'The sanitized filename already exists. Choose a different name.'}
            $Row.nameID=$name
            return $true
        }catch{Write-Host ('  '+$_.Exception.Message) -ForegroundColor Yellow}
    }
}
function Edit-CmdCreatorSection($Row,[string]$Section,$Fields,$Guide){
    $candidate=Copy-CreatorRow $Row
    Show-Page ("Boxer Creator | "+$Section)
    Show-Note 'Enter keeps the current value; Q cancels this entire section.'
    if($Section -eq 'Skills'){
        for($i=0;$i -lt 6;$i++){
            $spec=$Guide.skills[$i]
            $value=Read-CmdCreatorValue $spec.name $candidate.skill[$i] 0 25 0 $spec.description @()
            if($null -eq $value){return $null}
            $candidate.skill[$i]=$value
        }
    }
    foreach($key in $Fields.Keys){
        $spec=$Fields[$key]
        if($spec[4] -ne $Section){continue}
        $help=[string]$Guide.help.$key
        if($key -eq 'height'){$help+=' Current: '+(Get-CmdCreatorDisplay $candidate $key $Guide)+'.'}
        $value=Read-CmdCreatorValue $spec[0] $candidate.$key $spec[1] $spec[2] $spec[3] $help @($Guide.choices.$key)
        if($null -eq $value){return $null}
        $candidate.$key=$value
    }
    if($Section -eq 'Skills'){
        $default=if($candidate.earlyKO){'Y'}else{'N'}
        $early=Read-Choice "Early KO tendency? (Y/N, Q = cancel section, Enter = $default)" @('Y','N','Q') $default
        if($early -eq 'Q'){return $null}
        $candidate.earlyKO=($early -eq 'Y')
        if($candidate.iqLo -gt $candidate.iqHi){Write-Host 'IQ lower bound must not exceed upper bound. Section was not changed.' -ForegroundColor Yellow;return $null}
    }
    Assert-BoxerPreset $candidate (Get-CreatorTemplate)
    return $candidate
}
function Show-CmdCreatorPreview($Row,$Fields,$Guide){
    Show-Page ('Preview | '+$Row.nameID)
    for($i=0;$i -lt 6;$i++){Write-Host ('  {0,-18} {1,4} / 25' -f $Guide.skills[$i].name,$Row.skill[$i])}
    Write-Host ('  Total: {0} / 150' -f (($Row.skill | Measure-Object -Sum).Sum)) -ForegroundColor Cyan
    foreach($section in @('Skills','Appearance','Gear','Personality')){
        Write-Host ("  "+$section) -ForegroundColor Cyan
        foreach($key in $Fields.Keys){if($Fields[$key][4] -eq $section){Write-Host ('    {0,-24} {1}' -f $Fields[$key][0],(Get-CmdCreatorDisplay $Row $key $Guide))}}
    }
    Write-Host ('  Early KO tendency: '+[string]$Row.earlyKO)
    Write-Host ('  Record: {0}-{1}-{2}' -f $Row.wins,$Row.losses,$Row.draws)
}
function Invoke-CmdBoxerCreator([string]$Root){
    $dir=Join-Path ([IO.Path]::GetFullPath($Root)) 'mods\Taes Enhanced Roster'
    $folder=Join-Path $dir 'CustomBoxers'
    $backup=Join-Path $dir 'backups\creator-profiles'
    if(!(Test-Path -LiteralPath $folder -PathType Container)){throw 'CustomBoxers folder missing. Extract the entire mod into the selected game folder.'}
    $fields=Get-CreatorFields;$guide=Get-CreatorGuide;$protected=Get-FolderBaseNames
    $saved=$false
    while($true){
        Show-Page 'Boxer Creator | Command Line'
        Show-Note 'Create original boxers or customize a favorite fighter. No game files are changed until you import.'
        Show-Option '1' 'New Boxer'
        Show-Option '2' 'Edit Existing Folder Boxer'
        Show-Option '3' 'Duplicate Existing Folder Boxer'
        Show-Option '0' 'Return to Launcher'
        $mode=Read-Choice 'Choose a creator action (Enter = return)' @('1','2','3','0') '0'
        if($mode -eq '0'){if($saved){return 0};return 2}
        $editing=$null
        try{
            if($mode -eq '1'){
                $row=Get-CreatorTemplate
            }else{
                $inventory=@(Get-CreatorInventory $folder)
                if($inventory.Count -eq 0){Show-Note 'No folder profiles found. Create a boxer first.';continue}
                $allowed=@('0')
                for($i=0;$i -lt $inventory.Count;$i++){
                    $key=[string]($i+1);$allowed+=$key
                    Show-Option $key ([string]$inventory[$i].row.nameID) ([string]$inventory[$i].file)
                }
                Show-Option '0' 'Cancel'
                $selected=Read-Choice 'Select a fighter (Enter = cancel)' $allowed '0'
                if($selected -eq '0'){continue}
                $entry=$inventory[[int]$selected-1]
                if($mode -eq '2'){
                    if($protected.ContainsKey([string]$entry.row.nameID)){Show-Note 'Protected base fighter. Duplicate it instead.';continue}
                    $editing=$entry;$row=Copy-CreatorRow $entry.row
                }else{$row=New-CmdCreatorDuplicate $entry.row}
            }
            if($null -eq $editing -and !(Read-CmdCreatorName $row $folder $protected)){continue}
            while($true){
                Show-Page ('Editing | '+$row.nameID)
                Show-Option '1' 'Skills and Fighting Style'
                Show-Option '2' 'Appearance'
                Show-Option '3' 'Gear and Colors'
                Show-Option '4' 'Personality'
                Show-Option '5' 'Preview All Attributes'
                if($null -eq $editing){Show-Option '6' 'Change Name'}
                Show-Option '7' 'Save Fighter to CustomBoxers'
                Show-Option '0' 'Discard and Return'
                $allowed=@('1','2','3','4','5','7','0')
                if($null -eq $editing){$allowed+='6'}
                $action=Read-Choice 'Choose a section (Enter = preview)' $allowed '5'
                if($action -eq '0'){
                    if((Read-Choice 'Discard this unsaved work? (Y/N, Enter = N)' @('Y','N') 'N') -eq 'Y'){break}
                    continue
                }
                if($action -eq '5'){Show-CmdCreatorPreview $row $fields $guide;continue}
                if($action -eq '6'){[void](Read-CmdCreatorName $row $folder $protected);continue}
                if($action -eq '7'){
                    Show-CmdCreatorPreview $row $fields $guide
                    if((Read-Choice 'Save this profile? (Y/N, Enter = N)' @('Y','N') 'N') -ne 'Y'){continue}
                    try{
                        $result=Save-CreatorProfile $folder $backup $row $editing $protected
                        Show-OK ('Saved '+[IO.Path]::GetFileName($result.path)+' to CustomBoxers.')
                        if($result.backup){Show-Note 'The prior profile was backed up.'}
                        $saved=$true
                        break
                    }catch{Write-ModWarning ('Could not save: '+$_.Exception.Message);continue}
                }
                $section=switch($action){'1'{'Skills'} '2'{'Appearance'} '3'{'Gear'} '4'{'Personality'}}
                $next=Edit-CmdCreatorSection $row $section $fields $guide
                if($null -ne $next){$row=$next;Show-OK ($section+' updated in the editor (not saved yet).')}
            }
        }catch{Write-ModWarning ('Creator action stopped: '+$_.Exception.Message)}
    }
}
if($FunctionsOnly){return}
Remove-Item Env:\TAE_ROSTER_GUI -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'FolderOwnership.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
if(!$script:ModLogPath){Start-ModSessionLog}
try{
    if([string]::IsNullOrWhiteSpace($InstallRoot)){throw 'Launch this creator from Enhanced Roster > Legacy CMD Launcher > Option 9.'}
    $code=Invoke-CmdBoxerCreator $InstallRoot
    exit ([int]$code)
}catch{Write-ModWarning ('CMD creator stopped: '+$_.Exception.Message);exit 1}
