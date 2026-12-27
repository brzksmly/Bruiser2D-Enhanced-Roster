# Custom Roster++ page. The install and removal run through Launcher.ps1 like every other action.
$customPlus=New-ModLauncherTab 'CustomPlus' 'Custom Roster++' 'Special fighters with looks the boxer editor can''t make.'
$packCard=New-Object System.Windows.Forms.Panel
$packCard.BackColor=$script:ModGuiSurface;$packCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $customPlus $packCard 0 83 674 270 $tl
function Add-ModPackText($Card,[string]$Text,[int]$Size,[int]$X,[int]$Y,[int]$W,[int]$H,[switch]$Bold,[switch]$Muted){
    $label=New-ModGuiLabel $Text $Size -Bold:$Bold -Muted:$Muted
    $label.AutoSize=$false;$label.UseMnemonic=$false
    Place-ModWidget $Card $label $X $Y $W $H $tl
    return $label
}
function Add-ModPackButton($Card,[string]$Text,[string]$Key,[string]$Label,[int]$X,[switch]$Primary){
    $button=New-ModGuiButton $Text -Primary:$Primary;$button.AutoSize=$false
    $button.MinimumSize=[System.Drawing.Size]::new(112,36)
    $button.Tag=[pscustomobject]@{key=$Key;label=$Label}
    Place-ModWidget $Card $button $X 15 122 36 $tl;$button.BringToFront();Add-ModLockedText $button
    $button.Add_Click({param($sender,$e);Start-ModDashboardAction $sender.Tag.key $sender.Tag.label})
    [void]$script:guiActionButtons.Add($button)
    return $button
}
[void](Add-ModPackText $packCard 'Holiday Pack - Santa & The Grinch' 11 13 5 447 23 -Bold)
[void](Add-ModPackText $packCard "A holiday showdown with custom looks that move, duck and`npunch along with your boxers." 9 13 30 385 34 -Muted)
# One button: Install Pack, Update Pack or Remove Pack, whichever fits this game file.
$script:guiPackButton=Add-ModPackButton $packCard 'Install Pack' '15' 'Install Holiday Pack' 535
function Set-ModPackButton([string]$Text,[bool]$On){
    $button=$script:guiPackButton;$look="$Text|$On"
    if($button.Enabled -ne $On){$button.Enabled=$On}
    if($script:guiPackLook -ceq $look){return}
    $script:guiPackLook=$look;$button.Text=$Text;$button.Tag.label=($Text -replace 'Pack$','Holiday Pack')
    $button.Tag.key='15';if($Text -eq 'Remove Pack'){$button.Tag.key='16'}
    Set-ModGuiButtonTheme $button ($On -and $Text -ne 'Remove Pack')
}
foreach($row in @(
    @(78,20,'Santa','Red hat, long white beard and hair, white eyebrows and a bigger belly.'),
    @(104,20,'The Grinch','Green skin, a shaggy tuft and extra fur that matches his hair color.'),
    @(130,36,'Where you see it','In fights, career screens, weigh-ins, press conferences, the health bar, cutman, Arcade and winner screens.'),
    @(172,20,'What stays the same','Every other boxer, all stats, your roster and your careers.'),
    @(198,20,'Removing it','Takes out Santa, The Grinch and their looks. Everything else is kept.')
)){
    [void](Add-ModPackText $packCard $row[2] 9 13 $row[0] 134 20 -Bold)
    [void](Add-ModPackText $packCard $row[3] 9 150 $row[0] 508 $row[1] -Muted)
}
[void](Add-ModPackText $packCard 'Roster check' 9 13 224 134 20 -Bold)
$script:guiPackStatus=Add-ModPackText $packCard 'Checking your game...' 9 150 224 508 20 -Bold
$script:guiPackHelp=Add-ModPackText $packCard '' 9 150 244 508 20 -Muted

# Import Look to Career: gives the career boxer the look of a boxer from CustomBoxers.
$lookCard=New-Object System.Windows.Forms.Panel
$lookCard.BackColor=$script:ModGuiSurface;$lookCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $customPlus $lookCard 0 361 674 166 $tl
[void](Add-ModPackText $lookCard 'Import Look to Career' 11 13 5 447 23 -Bold)
[void](Add-ModPackText $lookCard 'Gives your career boxer the look of a boxer you created. Only the look changes.' 9 13 30 515 20 -Muted)
function Add-ModLookButton([string]$Text,[string]$Action,[int]$X,[int]$Y,[int]$W,[int]$H){
    $button=New-ModGuiButton $Text;$button.AutoSize=$false;$button.MinimumSize=[System.Drawing.Size]::new($W,$H)
    if($H -lt 28){$button.Font=[System.Drawing.Font]::new('Segoe UI',8.5,[System.Drawing.FontStyle]::Bold)}
    $button.Tag=$Action;$button.Enabled=$false
    Place-ModWidget $lookCard $button $X $Y $W $H $tl;$button.BringToFront();Add-ModLockedText $button
    $button.Add_Click({param($sender,$e);$boxer='';if($sender.Tag -eq 'look'){$boxer=[string]$script:guiLookBoxers.SelectedItem};Start-ModCheatAction $sender.Tag 0 ([string]$script:guiLookSlots.SelectedItem) $boxer})
    return $button
}
$script:guiLookUndo=Add-ModLookButton 'Undo Last Change' 'lookUndo' 535 8 122 26
[void](Add-ModPackText $lookCard 'Career Save' 9 13 63 90 20 -Bold)
$script:guiLookSlots=New-ModPickList;Add-ModPickList $lookCard $script:guiLookSlots 105 59 150 28
[void](Add-ModPackText $lookCard 'Boxer' 9 272 63 46 20 -Bold)
$script:guiLookBoxers=New-ModPickList;Add-ModPickList $lookCard $script:guiLookBoxers 320 59 190 28
$script:guiLookApply=Add-ModLookButton 'Use This Look' 'look' 525 55 132 36
$script:guiLookStatus=Add-ModPackText $lookCard '' 9 13 98 645 20 -Bold
$lookNote=Add-ModPackText $lookCard "Advanced customizations need the Holiday Pack. Santa and The Grinch also rename your career`nboxer to match, because their looks follow the name." 9 13 122 645 36 -Bold
$lookNote.ForeColor=$script:ModGuiYellow
$script:guiLookBright=$null;$script:guiLookFolderKey='-';$script:guiLookFolderError='';$script:guiLookBusy=$false
function Update-ModLookBoxers {
    # The folder is read again only after a file in it changes.
    $folder=Join-Path $script:guiRoot 'mods\Taes Enhanced Roster\CustomBoxers';$key=''
    if(Test-Path -LiteralPath $folder -PathType Container){$key=$folder+'|'+(@(Get-ChildItem -LiteralPath $folder -File -Filter '*.json' | Sort-Object Name | ForEach-Object {$_.Name+$_.Length+$_.LastWriteTimeUtc.Ticks}) -join '|')}
    if($key -ceq $script:guiLookFolderKey){return}
    $script:guiLookFolderKey=$key;$script:guiLookFolderError='';$names=@()
    if($key){
        try{$names=@(Get-CreatorInventory $folder | ForEach-Object {[string]$_.row.nameID} | Sort-Object -Unique)}
        catch{$script:guiLookFolderError=$_.Exception.Message;Write-ModLog ('Import look list: '+$_.Exception.Message) 'WARN'}
    }
    $old=[string]$script:guiLookBoxers.SelectedItem;$script:guiLookBoxers.BeginUpdate()
    try{
        $script:guiLookBoxers.Items.Clear();foreach($name in $names){[void]$script:guiLookBoxers.Items.Add($name)}
        if($script:guiLookBoxers.Items.Contains($old)){$script:guiLookBoxers.SelectedItem=$old}elseif($script:guiLookBoxers.Items.Count -gt 0){$script:guiLookBoxers.SelectedIndex=0}
    }finally{$script:guiLookBoxers.EndUpdate()}
}
function Update-ModLookState {
    if($script:guiLookBusy){return}
    $script:guiLookBusy=$true
    try{
        $free=($null -eq $script:guiJob)
        if($free){[void](Update-ModSlotList $script:guiLookSlots);Update-ModLookBoxers}
        $slot=[string]$script:guiLookSlots.SelectedItem;$boxer=[string]$script:guiLookBoxers.SelectedItem;$view=Get-ModCareerView $slot
        $line='';$tone='Blue';$can=$false;$undo=$false
        if(!$slot){$line='No career save found. Create a career in Bruisers first.';$tone='Red'}
        elseif($null -eq $view){$line='This career save could not be read. Open it in Bruisers once, then try again.';$tone='Red'}
        elseif($script:guiLookFolderError){$line='A file in CustomBoxers needs attention. See Create Boxer.';$tone='Red'}
        elseif(!$boxer){$line='No boxers yet. Make one in Create Boxer, or install the Holiday Pack.';$tone='Red'}
        elseif($script:guiGameState -ne 'Closed'){$line='Close Bruisers to change your career look.';$tone='Red'}
        elseif((Test-ModSpecialName $boxer) -and !(Test-ModPackInGame $script:guiRoot)){$line="$boxer needs the Holiday Pack. Select Install Pack above first.";$tone='Red'}
        else{$line='Career: '+$view.info.name+'   |   '+$view.info.level+'   |   Age: '+$view.info.age+'.';$can=$true}
        if($null -ne $view -and $script:guiGameState -eq 'Closed'){$undo=Test-ModUndoLook $script:guiRoot $slot $view.raw $view.info}
        if($script:guiLookStatus.Text -cne $line){$script:guiLookStatus.Text=$line}
        $script:guiLookStatus.ForeColor=switch($tone){'Red'{$script:ModGuiRed} default{$script:ModGuiBlue}}
        $on=($free -and $can)
        if($script:guiLookBright -ne $on){Set-ModGuiButtonTheme $script:guiLookApply $on;$script:guiLookBright=$on}
        foreach($pair in @(@($script:guiLookApply,$on),@($script:guiLookUndo,($free -and $undo)))){if($pair[0].Enabled -ne $pair[1]){$pair[0].Enabled=$pair[1]}}
        Set-ModPickList $script:guiLookSlots $free;Set-ModPickList $script:guiLookBoxers $free
    }catch{$script:guiLookStatus.Text='Career looks could not be checked.';$script:guiLookApply.Enabled=$false;$script:guiLookUndo.Enabled=$false;Write-ModLog ('Import look: '+$_.Exception.Message) 'WARN'}
    finally{$script:guiLookBusy=$false}
}
$script:guiLookSlots.Add_SelectedIndexChanged({Update-ModLookState})
$script:guiLookBoxers.Add_SelectedIndexChanged({Update-ModLookState})

$packSoonCard=New-Object System.Windows.Forms.Panel
$packSoonCard.BackColor=$script:ModGuiSurface;$packSoonCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $customPlus $packSoonCard 0 535 674 68 $tl
[void](Add-ModPackText $packSoonCard 'Coming Soon' 11 13 5 447 23 -Bold)
[void](Add-ModPackText $packSoonCard "New challengers are on the way. Custom boxers and public figures are stepping into the ring,`neach with a look made just for them." 9 13 30 645 34 -Muted)
$customPlus.AutoScrollMinSize=[System.Drawing.Size]::new(0,612)

# data.win is large, so it is read in the background and only again after it changes.
$script:guiPackLook=$null;$script:guiPackKey='';$script:guiPackHash='';$script:guiPackJob=$null
$script:guiKnownBuild=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json')))
function Get-ModPackFileKey {
    $live=Join-Path $script:guiRoot 'data.win'
    if(!(Test-Path -LiteralPath $live -PathType Leaf)){return ''}
    $item=Get-Item -LiteralPath $live
    return ($item.FullName+'|'+$item.Length+'|'+$item.LastWriteTimeUtc.Ticks)
}
function Update-ModPackStatus {
    $key=Get-ModPackFileKey
    if($null -ne $script:guiPackJob -and $script:guiPackJob.async.IsCompleted){
        $done=$script:guiPackJob;$script:guiPackJob=$null
        try{$result=@($done.shell.EndInvoke($done.async));if($result.Count -eq 1 -and $result[0]){$script:guiPackHash=[string]$result[0];$script:guiPackKey=$done.key}}
        catch{Write-ModLog ('Roster check: '+$_.Exception.Message) 'WARN'}
        finally{$done.shell.Dispose()}
    }
    $state='Checking'
    if(!$key){$state='NoGame'}
    elseif($key -ceq $script:guiPackKey){$state=Get-ModPackState $script:guiPackHash $script:guiKnownBuild}
    elseif($null -eq $script:guiPackJob -and $null -eq $script:guiJob){
        # Shared for writing and deleting, so this never blocks an install or the game.
        $shell=[PowerShell]::Create().AddScript({
            param($Core,$Path)
            . $Core
            Get-ModBaseGameHash $Path
        }).AddArgument((Join-Path $PSScriptRoot 'CheatCore.ps1')).AddArgument((Join-Path $script:guiRoot 'data.win'))
        $script:guiPackJob=[pscustomobject]@{shell=$shell;async=$shell.BeginInvoke();key=$key}
    }
    $view=switch($state){
        'Ready'{@('Enhanced Roster is installed. You are ready to install the pack.','Close Bruisers, then select Install Pack.','Blue')}
        'Installed'{@('The Holiday Pack is installed.','Find Santa Claus and The Grinch in Quick Play > Custom.','Blue')}
        'BrokenPack'{@('This is the first Holiday Pack build, which stops the game.','Close Bruisers and select Remove Pack, then install the pack again.','Red')}
        'NoRoster'{@('Enhanced Roster is not installed. You need it before this pack.','Open the Roster tab and select Install / Update at the top. Then come back here.','Red')}
        'OldRoster'{@('Your Enhanced Roster is an older version. Update it before this pack.','Open the Roster tab and select Install / Update at the top. Then come back here.','Red')}
        'OldPack'{@('A Holiday Pack update is ready, with better looks.','Close Bruisers, then select Update Pack.','Red')}
        'Unsupported'{@('This game version is not supported by the pack yet.','Nothing will be changed. If Steam just updated Bruisers, check for a launcher update.','Red')}
        'NoGame'{@('Choose your Bruisers game folder first.','Select Browse Game Folder on the right.','Red')}
        default{@('Checking your game...','This takes a few seconds.','Muted')}
    }
    if($script:guiPackStatus.Text -cne $view[0]){$script:guiPackStatus.Text=$view[0]}
    if($script:guiPackHelp.Text -cne $view[1]){$script:guiPackHelp.Text=$view[1]}
    $script:guiPackStatus.ForeColor=switch($view[2]){'Blue'{$script:ModGuiBlue} 'Red'{$script:ModGuiRed} default{$script:ModGuiMuted}}
    $free=($null -eq $script:guiJob)
    # Remove is also offered when a Steam update took the looks out but left the pack's boxers behind.
    $folder=Join-Path $script:guiRoot 'mods\Taes Enhanced Roster\CustomBoxers'
    $left=(Test-Path -LiteralPath (Join-Path $folder 'Santa_Claus.json')) -or (Test-Path -LiteralPath (Join-Path $folder 'The_Grinch.json'))
    if($state -eq 'Ready'){Set-ModPackButton 'Install Pack' $free}
    elseif($state -eq 'OldPack'){Set-ModPackButton 'Update Pack' $free}
    elseif($state -in @('Installed','BrokenPack')){Set-ModPackButton 'Remove Pack' $free}
    elseif($left -and $state -in @('NoRoster','OldRoster','Unsupported')){Set-ModPackButton 'Remove Pack' $free}
    elseif($state -eq 'Checking'){
        # Keeps its name for the few seconds the check takes.
        $name=$script:guiPackButton.Text
        if($null -eq $script:guiPackLook -and (Test-ModPackInGame $script:guiRoot)){$name='Remove Pack'}
        Set-ModPackButton $name $false
    }else{Set-ModPackButton 'Install Pack' $false}
    Update-ModLookState
}
