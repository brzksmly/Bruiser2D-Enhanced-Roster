# Cheats page. Every change runs in the background through Cheats.ps1 while Bruisers is closed.
$script:ModGuiYellow=[System.Drawing.Color]::FromArgb(242,201,76)
$script:guiCheatFlag=Join-Path $script:ModRoot 'cheats-enabled.flag'
$script:guiCheatsUnlocked=(Test-Path -LiteralPath $script:guiCheatFlag -PathType Leaf)
$script:guiCheatButtons=@{};$script:guiCheatPrimary=@{};$script:guiCheatLook=@{}
$script:guiCareerCache=@{}
$script:ModGuiLocked=[System.Drawing.Color]::FromArgb(119,119,125)
function Add-ModLockedText($Button){
    # Windows draws disabled text almost black on dark buttons, so it is drawn again in gray.
    $Button.Add_Paint({
        param($sender,$e)
        if($sender.Enabled){return}
        $area=$sender.ClientRectangle;$area.Inflate(-1,-1)
        $brush=[System.Drawing.SolidBrush]::new($sender.BackColor)
        try{$e.Graphics.FillRectangle($brush,$area)}finally{$brush.Dispose()}
        $flags=[System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::SingleLine -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics,$sender.Text,$sender.Font,$area,$script:ModGuiLocked,$flags)
    })
}
function Add-ModPickList($Parent,$List,[int]$X,[int]$Y,[int]$W,[int]$H){
    # A locked list is covered by a plain picture of itself, in the launcher colors.
    Place-ModWidget $Parent $List $X $Y $W $H $tl
    $cover=New-Object System.Windows.Forms.Panel;$cover.BackColor=$script:ModGuiInput;$cover.Tag=$List;$cover.Visible=$false
    Place-ModWidget $Parent $cover $X $Y $W $H $tl
    $cover.Add_Paint({
        param($sender,$e)
        $line=[System.Drawing.Pen]::new($script:ModGuiLine);$ink=[System.Drawing.SolidBrush]::new($script:ModGuiLocked)
        try{
            $e.Graphics.DrawRectangle($line,0,0,$sender.Width-1,$sender.Height-1)
            $flags=[System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
            [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics,[string]$sender.Tag.SelectedItem,$sender.Tag.Font,[System.Drawing.Rectangle]::new(4,1,$sender.Width-28,$sender.Height-2),$script:ModGuiLocked,$flags)
            $x=$sender.Width-15;$y=[int]($sender.Height/2)-2
            $e.Graphics.FillPolygon($ink,[System.Drawing.Point[]]@([System.Drawing.Point]::new($x,$y),[System.Drawing.Point]::new($x+8,$y),[System.Drawing.Point]::new($x+4,$y+5)))
        }finally{$line.Dispose();$ink.Dispose()}
    })
    $List.Tag.cover=$cover
}
function Set-ModPickList($List,[bool]$On){
    if($List.Tag.on -eq $On){if(!$On){$List.Tag.cover.Invalidate()};return}
    $List.Tag.on=$On;$List.Enabled=$On;$List.Tag.cover.Visible=!$On;$List.Tag.cover.Height=$List.Height
    if(!$On){$List.Tag.cover.BringToFront()}
}
function New-ModPickList {
    # Drawn here so the list keeps the launcher colors.
    $list=New-Object System.Windows.Forms.ComboBox
    $list.DropDownStyle='DropDownList';Set-ModGuiInputTheme $list
    $list.DrawMode=[System.Windows.Forms.DrawMode]::OwnerDrawFixed;$list.ItemHeight=22
    $list.Tag=[pscustomobject]@{paper=$script:ModGuiInput;pick=$script:ModGuiLine;ink=$script:ModGuiInk;off=$script:ModGuiLocked;cover=$null;on=$true}
    $list.Add_DrawItem({
        param($sender,$e)
        $c=$sender.Tag;$bg=$c.paper;$fg=$c.ink
        if(!$sender.Enabled){$fg=$c.off}
        elseif(($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -and !($e.State -band [System.Windows.Forms.DrawItemState]::ComboBoxEdit)){$bg=$c.pick}
        $brush=[System.Drawing.SolidBrush]::new($bg)
        try{
            $e.Graphics.FillRectangle($brush,$e.Bounds)
            if($e.Index -ge 0 -and $e.Index -lt $sender.Items.Count){
                $flags=[System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
                [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics,[string]$sender.Items[$e.Index],$sender.Font,$e.Bounds,$fg,$flags)
            }
        }finally{$brush.Dispose()}
    })
    return $list
}
# Reads a career once and again only after it changes.
function Get-ModCareerView([string]$Slot){
    if(!$Slot){return $null}
    $path=Join-Path (Get-ModSaveFolder) $Slot
    if($Slot -notmatch '^slot_[0-9]+\.json$' -or !(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    $item=Get-Item -LiteralPath $path;$key=[string]$item.LastWriteTimeUtc.Ticks+'|'+$item.Length
    $kept=$script:guiCareerCache[$Slot]
    if($null -ne $kept -and $kept.key -ceq $key){return $kept.view}
    $view=$null
    try{$raw=[IO.File]::ReadAllText($path);$view=[pscustomobject]@{raw=$raw;info=(Get-ModCareerInfo $raw);potential=(Get-ModPotential $raw);mob=(Get-ModMob $raw)}}
    catch{Write-ModLog ('Career slot preview: '+$_.Exception.Message) 'WARN'}
    $script:guiCareerCache[$Slot]=[pscustomobject]@{key=$key;view=$view}
    return $view
}
function Update-ModSlotList($List){
    # Keeps the selection. Returns true when the list changed.
    $names=@(Get-ModCareerCheatSlots | ForEach-Object {$_.Name});$old=[string]$List.SelectedItem
    if((@($List.Items) -join '|') -ceq ($names -join '|')){return $false}
    $List.BeginUpdate()
    try{
        $List.Items.Clear();foreach($name in $names){[void]$List.Items.Add($name)}
        if($List.Items.Contains($old)){$List.SelectedItem=$old}elseif($List.Items.Count -gt 0){$List.SelectedIndex=0}
    }finally{$List.EndUpdate()}
    return $true
}
$cheats=New-ModLauncherTab 'Cheats' 'Cheats' 'Optional single-player bonuses. Save and close Bruisers before making changes.'
function Add-ModCheatText($Parent,[string]$Text,[int]$Size,[int]$X,[int]$Y,[int]$W,[int]$H,[switch]$Bold,[switch]$Muted){
    $label=New-ModGuiLabel $Text $Size -Bold:$Bold -Muted:$Muted;$label.AutoSize=$false;$label.UseMnemonic=$false
    Place-ModWidget $Parent $label $X $Y $W $H $tl
    return $label
}
function Add-ModCheatButton($Parent,[string]$Text,[string]$Name,[string]$Action,[double]$Amount,[int]$X,[int]$Y,[int]$W,[int]$H,[switch]$Primary){
    $button=New-ModGuiButton $Text;$button.AutoSize=$false;$button.UseMnemonic=$false
    $button.MinimumSize=[System.Drawing.Size]::new($W,$H)
    if($H -lt 28){$button.Font=[System.Drawing.Font]::new('Segoe UI',8.5,[System.Drawing.FontStyle]::Bold)}
    $button.Tag=[pscustomobject]@{action=$Action;amount=$Amount}
    Place-ModWidget $Parent $button $X $Y $W $H $tl
    Add-ModLockedText $button
    $button.BringToFront();$button.Enabled=$false
    $button.Add_Click({param($sender,$e);Start-ModCheatAction $sender.Tag.action $sender.Tag.amount})
    $script:guiCheatButtons[$Name]=$button;$script:guiCheatPrimary[$Name]=[bool]$Primary
    return $button
}
function Set-ModCheatButton([string]$Name,[bool]$On){
    # White only while it can be used.
    $button=$script:guiCheatButtons[$Name];$bright=($On -and $script:guiCheatPrimary[$Name])
    if($script:guiCheatLook[$Name] -ne $bright){
        $font=$button.Font;Set-ModGuiButtonTheme $button $bright;$button.Font=$font;$script:guiCheatLook[$Name]=$bright
    }
    if($button.Enabled -ne $On){$button.Enabled=$On}
}
$warningText=Add-ModCheatText $cheats 'Cheats can make Career too easy and less rewarding. Use them at your own risk.' 10 0 69 534 22 -Bold
$warningText.ForeColor=$script:ModGuiYellow
if([System.Windows.Forms.TextRenderer]::MeasureText($warningText.Text,$warningText.Font).Width -gt $warningText.Width){$warningText.Font=[System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)}

# Hold the button for 5 seconds, once. The choice is remembered on this PC.
$script:guiCheatHold=New-ModGuiButton 'Hold 5s to Enable' -Primary
$script:guiCheatHold.AutoSize=$false;$script:guiCheatHold.MinimumSize=[System.Drawing.Size]::new(112,28)
$script:guiCheatHold.Font=[System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
Place-ModWidget $cheats $script:guiCheatHold 538 65 136 28 $tl;$script:guiCheatHold.BringToFront()
Add-ModLockedText $script:guiCheatHold
$script:guiHoldStart=[DateTime]::MinValue
$script:guiHoldTimer=New-Object System.Windows.Forms.Timer;$script:guiHoldTimer.Interval=100
function Stop-ModCheatHold {
    $script:guiHoldTimer.Stop();$script:guiHoldStart=[DateTime]::MinValue
    if(!$script:guiCheatsUnlocked){$script:guiCheatHold.Text='Hold 5s to Enable'}
}
function Start-ModCheatHold {
    if($script:guiCheatsUnlocked -or $script:guiHoldTimer.Enabled -or $null -ne $script:guiJob){return}
    $script:guiHoldStart=[DateTime]::UtcNow;$script:guiCheatHold.Text='Keep Holding (5)';$script:guiHoldTimer.Start()
}
function Update-ModCheatHoldLook {
    if($script:guiCheatsUnlocked){
        Set-ModGuiButtonTheme $script:guiCheatHold $false
        $script:guiCheatHold.Font=[System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
        $script:guiCheatHold.Text='Cheats Enabled';$script:guiCheatHold.Enabled=$false
    }
}
$script:guiHoldTimer.Add_Tick({
    try{
        $left=5-([DateTime]::UtcNow-$script:guiHoldStart).TotalSeconds
        if($left -gt 0){$script:guiCheatHold.Text='Keep Holding ('+[Math]::Ceiling($left)+')';return}
        $script:guiHoldTimer.Stop()
        [IO.File]::WriteAllText($script:guiCheatFlag,'Cheats enabled on this PC.')
        $script:guiCheatsUnlocked=$true
        Write-ModLog 'Cheats enabled.'
        Update-ModCheatHoldLook;Refresh-ModCheatPanel
    }catch{
        Stop-ModCheatHold;Write-ModLog ('Cheats could not be enabled: '+$_.Exception.Message) 'WARN'
        Show-ModNotice 'Cheats could not be enabled. Check folder permissions.' 'Cheats'
    }
})
$script:guiCheatHold.Add_MouseDown({param($sender,$e);if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){Start-ModCheatHold}})
$script:guiCheatHold.Add_MouseUp({Stop-ModCheatHold})
$script:guiCheatHold.Add_MouseMove({param($sender,$e);if($script:guiHoldTimer.Enabled -and !$sender.ClientRectangle.Contains($e.Location)){Stop-ModCheatHold}})
$script:guiCheatHold.Add_KeyDown({param($sender,$e);if($e.KeyCode -eq [System.Windows.Forms.Keys]::Space){Start-ModCheatHold}})
$script:guiCheatHold.Add_KeyUp({Stop-ModCheatHold})
$script:guiCheatHold.Add_LostFocus({Stop-ModCheatHold})

[void](Add-ModCheatText $cheats 'Career Save' 11 0 102 136 26 -Bold)
$script:guiCheatSlots=New-ModPickList
Add-ModPickList $cheats $script:guiCheatSlots 145 100 380 28
$script:guiCheatRefresh=New-ModGuiButton 'Refresh';$script:guiCheatRefresh.AutoSize=$false
$script:guiCheatRefresh.MinimumSize=[System.Drawing.Size]::new(112,34)
Place-ModWidget $cheats $script:guiCheatRefresh 538 97 136 34 $tl
Add-ModLockedText $script:guiCheatRefresh
$script:guiCheatReadout=Add-ModCheatText $cheats 'Select an existing career slot.' 10 0 137 674 44 -Muted

function Add-ModCheatCard([int]$Y,[int]$Height,[string]$Title,[string]$Detail,[int]$DetailWidth=649){
    $card=New-Object System.Windows.Forms.Panel
    $card.BackColor=$script:ModGuiSurface;$card.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
    Place-ModWidget $cheats $card 0 $Y 674 $Height $tl
    [void](Add-ModCheatText $card $Title 11 12 5 400 23 -Bold)
    $text=Add-ModCheatText $card $Detail 9 12 28 $DetailWidth 20 -Muted
    $card.Tag=$text
    return $card
}
$moneyCard=Add-ModCheatCard 186 90 'Career Money' 'Adds money to the selected career. Use it as often as you like.' 525
[void](Add-ModCheatButton $moneyCard 'Undo Last Change' 'cashUndo' 'cashUndo' 0 541 6 122 24)
$x=12;foreach($item in @(@('+ $1K',1000),@('+ $5K',5000),@('+ $10K',10000),@('+ $25K',25000),@('+ $50K',50000))){
    [void](Add-ModCheatButton $moneyCard $item[0] ('cash'+$item[1]) 'cashAdd' $item[1] $x 52 88 30 -Primary);$x+=96
}
[void](Add-ModCheatButton $moneyCard 'Lose All Money' 'cashLose' 'cashLose' 0 498 52 165 30)
$trainCard=Add-ModCheatCard 284 90 'Career Training' 'Adds skill points to spend. Use it as often as you like.' 525
[void](Add-ModCheatButton $trainCard 'Undo Last Change' 'skillUndo' 'skillUndo' 0 541 6 122 24)
$x=12;foreach($amount in @(1,2,3,5,10)){[void](Add-ModCheatButton $trainCard "+ $amount SP" "skill$amount" 'skillAdd' $amount $x 52 88 30 -Primary);$x+=96}
[void](Add-ModCheatButton $trainCard 'Lose All Skill Points' 'skillLose' 'skillLose' 0 498 52 165 30)
$potentialCard=Add-ModCheatCard 382 108 'Attribute Potential' "Your career can have a hidden limit on how high each skill goes, from 15 to 24.`nUnlock Maximum raises all six limits to 24. It adds no skill, so you still train." 525
$potentialCard.Tag.Height=36
[void](Add-ModCheatButton $potentialCard 'Undo Last Change' 'potentialUndo' 'potentialUndo' 0 541 6 122 24)
$script:guiPotentialText=Add-ModCheatText $potentialCard '' 9 12 75 480 22 -Bold
$script:guiPotentialText.ForeColor=$script:ModGuiBlue
[void](Add-ModCheatButton $potentialCard 'Unlock Maximum' 'potentialUnlock' 'potentialUnlock' 0 498 70 165 30 -Primary)
$ageCard=Add-ModCheatCard 498 125 'Career Age' 'Pausing affects every career on this PC. Paused opponents rarely retire, so fewer new fighters join.'
$script:guiAgeText=@{}
foreach($row in @(@('ageMine','My Age',52),@('ageOthers','Other Fighters',87))){
    [void](Add-ModCheatText $ageCard $row[1] 10 12 ($row[2]+5) 130 22 -Bold)
    [void](Add-ModCheatButton $ageCard 'Pause' ($row[0]+'On') ($row[0]+'On') 0 145 $row[2] 104 30 -Primary)
    [void](Add-ModCheatButton $ageCard 'Unpause' ($row[0]+'Off') ($row[0]+'Off') 0 257 $row[2] 104 30)
    $script:guiAgeText[$row[0]]=Add-ModCheatText $ageCard '' 10 372 ($row[2]+5) 290 22 -Bold
    $script:guiAgeText[$row[0]].ForeColor=$script:ModGuiBlue
}
$healCard=Add-ModCheatCard 631 58 'Heal My Boxer' 'Clears heart damage and scar tissue.' 525
$script:guiHealText=$healCard.Tag
[void](Add-ModCheatButton $healCard 'Heal' 'heal' 'heal' 0 541 13 122 30 -Primary)
$mobCard=Add-ModCheatCard 697 58 'Calm the Mob' 'Puts you on good terms with the mob.' 392
$script:guiMobText=$mobCard.Tag
[void](Add-ModCheatButton $mobCard 'Calm' 'mobCalm' 'mobCalm' 0 411 13 122 30 -Primary)
[void](Add-ModCheatButton $mobCard 'Undo' 'mobUndo' 'mobUndo' 0 541 13 122 30)
$backupCard=Add-ModCheatCard 763 58 'Career Backup' 'Keeps a copy of the selected career.' 390
$script:guiBackupText=$backupCard.Tag
[void](Add-ModCheatButton $backupCard 'Back Up' 'backup' 'backup' 0 411 13 122 30 -Primary)
[void](Add-ModCheatButton $backupCard 'Restore' 'restore' 'restore' 0 541 13 122 30)
$rematchCard=Add-ModCheatCard 829 58 'Rematch Last Fight' 'Takes your career back to just before your last fight.' 392
$script:guiRematchText=$rematchCard.Tag
[void](Add-ModCheatButton $rematchCard 'Rematch' 'rematch' 'rematch' 0 411 13 122 30 -Primary)
[void](Add-ModCheatButton $rematchCard 'Undo' 'rematchUndo' 'rematchUndo' 0 541 13 122 30)
$cheats.AutoScrollMinSize=[System.Drawing.Size]::new(0,895)

function Set-ModCheatLine($Label,[string]$Text){if($Label.Text -cne $Text){$Label.Text=$Text}}
function Set-ModCheatReadoutFailure([string]$Message){
    $script:guiCheatReadout.Text='Cheats could not be refreshed. Check session activity and select Refresh.'
    foreach($name in @($script:guiCheatButtons.Keys)){Set-ModCheatButton $name $false}
    Write-ModLog ('Cheats refresh stopped: '+$Message) 'WARN'
}
function Refresh-ModCheatPanel {
    if($null -ne $script:guiJob -or $script:guiRefreshingCheats){return}
    $script:guiRefreshingCheats=$true
    try{[void](Update-ModSlotList $script:guiCheatSlots)}
    catch{Set-ModCheatReadoutFailure $_.Exception.Message;return}
    finally{$script:guiRefreshingCheats=$false}
    Update-ModCheatReadout
}
function Update-ModCheatReadout {
    if($script:guiRefreshingCheats){return}
    try{
        $slot=[string]$script:guiCheatSlots.SelectedItem;$view=Get-ModCareerView $slot;$info=$null;$root=$script:guiRoot
        $culture=[Globalization.CultureInfo]::InvariantCulture
        $text='No valid career slot found. Create a career in Bruisers first.'
        if($slot){$text='Career slot could not be validated.'}
        if($null -ne $view){
            $info=$view.info
            $text='Career: '+$info.name+'   |   '+$info.level+'   |   Age: '+$info.age+'   |   Record: '+$info.record+".`nCurrent cash: `$"+$info.cash.ToString('N0',$culture)+'   |   Available skill points: '+$info.skillPoints.ToString('0.##',$culture)+'.'
        }
        $closed=($script:guiGameState -eq 'Closed');$free=($null -eq $script:guiJob)
        if(!$closed -and $null -ne $view){$text+='   |   Close Bruisers to change cheats.'}
        Set-ModCheatLine $script:guiCheatReadout $text
        $open=($script:guiCheatsUnlocked -and $free);$can=($open -and $closed);$career=($can -and $null -ne $info)
        Set-ModPickList $script:guiCheatSlots $open;$script:guiCheatRefresh.Enabled=$open
        foreach($name in @($script:guiCheatButtons.Keys)){if($name -match '^(cash|skill)[0-9]+$'){Set-ModCheatButton $name $career}}
        Set-ModCheatButton 'cashLose' ($career -and $info.cash -gt 0)
        Set-ModCheatButton 'skillLose' ($career -and $info.skillPoints -gt 0)
        Set-ModCheatButton 'cashUndo' ($career -and (Test-ModUndoValue $root $slot 'cash' $info))
        Set-ModCheatButton 'skillUndo' ($career -and (Test-ModUndoValue $root $slot 'skillPoints' $info))
        $limits=$null;if($null -ne $view){$limits=$view.potential}
        $undo=Get-ModPotentialUndo $root $slot $info $limits
        if($null -eq $info){$line='Select a career first.'}
        elseif($null -eq $limits){$line='Not available for this career.'}
        elseif($limits.open){$line='Every skill can reach 24.';if($undo.past){$line='Every skill can reach 24. No undo: already past an old limit.'}}
        # A limit the game still hides stays hidden here.
        else{$line='Limits: '+(@($limits.rows | ForEach-Object {$cap='?';if($_.known){$cap=$_.cap.ToString('0.#',$culture)};$_.name+' '+$cap}) -join ', ')+'.'}
        Set-ModCheatLine $script:guiPotentialText $line
        Set-ModCheatButton 'potentialUnlock' ($career -and $null -ne $limits -and !$limits.open)
        Set-ModCheatButton 'potentialUndo' ($career -and $undo.can)
        $live=Join-Path $root 'data.win'
        foreach($group in @('ageMine','ageOthers')){
            $state=Get-ModGameEditState $live $group;$ready=$true;$line='Currently aging.'
            if($state -eq 'Mixed'){$line='Needs to be set again.'}
            elseif($state -eq 'On'){$line='Paused.';if($group -eq 'ageMine' -and $null -ne $info){$line="Paused at age $($info.age)."}}
            elseif($state -ne 'Off'){$line='Not available for this game version.';$ready=$false}
            elseif($group -eq 'ageMine'){
                if($null -eq $info){$line='Select a career first.';$ready=$false}
                elseif($info.age -lt 17){$line="Age $($info.age): Pause available at 17.";$ready=$false}
                else{$line="Age $($info.age): Currently aging."}
            }
            Set-ModCheatLine $script:guiAgeText[$group] $line
            Set-ModCheatButton ($group+'On') ($can -and $ready -and $state -in @('Off','Mixed'))
            Set-ModCheatButton ($group+'Off') ($can -and $state -in @('On','Mixed'))
        }
        $line='Clears heart damage and scar tissue.'
        if($null -ne $info){$line+=' Now: heart damage '+$info.heartDamage.ToString('0.#',$culture)+', scar tissue '+$info.scarTissue.ToString('0.#',$culture)+'.'}
        Set-ModCheatLine $script:guiHealText $line
        Set-ModCheatButton 'heal' ($career -and ($info.heartDamage -gt 0 -or $info.scarTissue -gt 0))
        $mob=$null;if($null -ne $view){$mob=$view.mob}
        $line='Puts you on good terms with the mob.'
        if($null -ne $info -and $null -eq $mob){$line='Not available for this career.'}
        elseif($null -ne $mob){
            if($mob.why -eq 'Over'){$line='The mob is out of the picture in this career.'}
            elseif($mob.why -eq 'NotMet'){$line='You have not dealt with the mob in this career.'}
            elseif($mob.why -eq 'Coming'){$line='Too late. The mob is already coming for you.'}
            elseif($mob.last){$line='The mob gave you a last chance. One slip and it comes for you.'}
            elseif($mob.mood -lt 0){$line='The mob is unhappy: '+$mob.mood.ToString('0.#',$culture)+'. It can take your cash.'}
            elseif($mob.mood -eq 0){$line='The mob is neutral.'}
            elseif($mob.mood -lt 5){$line='The mob is friendly: '+$mob.mood.ToString('0.#',$culture)+' of 5.'}
            else{$line='The mob is as friendly as it gets: 5 of 5.'}
        }
        Set-ModCheatLine $script:guiMobText $line
        Set-ModCheatButton 'mobCalm' ($career -and $null -ne $mob -and !$mob.why -and ($mob.last -or $mob.mood -lt 5))
        Set-ModCheatButton 'mobUndo' ($career -and (Test-ModUndoMob $root $slot $info $mob))
        $kept=$null;$fight=$null;if($slot){$kept=Get-ModCareerBackupInfo $root $slot;$fight=Get-ModRematch $root $slot $info}
        $line='Keeps a copy of the selected career. Last backup: none yet.'
        if($null -ne $kept){$line='Last backup: '+$kept.name+', '+$kept.saved+'.'}
        Set-ModCheatLine $script:guiBackupText $line
        Set-ModCheatButton 'backup' $career
        Set-ModCheatButton 'restore' ($can -and $slot -and $null -ne $kept)
        $line='Last fight not saved. Start Bruisers with Play in this launcher.'
        if($null -ne $fight){$line='Back to just before your fight with '+$fight.opponent+'.'}
        Set-ModCheatLine $script:guiRematchText $line
        Set-ModCheatButton 'rematch' ($career -and $null -ne $fight)
        Set-ModCheatButton 'rematchUndo' ($career -and $null -ne (Get-ModRematchUndo $root $slot $info))
    }catch{Set-ModCheatReadoutFailure $_.Exception.Message}
}
function Get-ModCheatQuestion([string]$Action,[string]$Slot,[string]$Boxer){
    $view=Get-ModCareerView $Slot;$name='this career';if($null -ne $view){$name=$view.info.name}
    switch($Action){
        'cashLose'{"Set $name's money to `$0?"}
        'skillLose'{"Clear $name's unspent skill points? Trained skills are kept."}
        'potentialUnlock'{"Let $name train every skill up to 24? Current skills and skill points stay the same. Undo works until a skill passes its old limit."}
        'ageMineOn'{
            $text='Pause your age in every career on this PC? Your boxer stays the same age, and age no longer wears down health or skills.'
            foreach($file in @(Get-ModCareerCheatSlots)){
                $other=Get-ModCareerView $file.Name
                if($file.Name -cne $Slot -and $null -ne $other -and $other.info.age -lt 17){$text+="`n`n$($other.info.name) in $($file.Name) is $($other.info.age) and cannot turn pro while ages are paused."}
            }
            $text
        }
        'ageOthersOn'{'Pause the other fighters'' ages in every career on this PC? Fewer of them retire, so fewer new fighters and rivals join.'}
        'restore'{$kept=Get-ModCareerBackupInfo $script:guiRoot $Slot;"Replace $name in $Slot with the backup of $($kept.name) from $($kept.saved)?"}
        'rematch'{$fight=Get-ModRematch $script:guiRoot $Slot $view.info;"Go back to just before the fight with $($fight.opponent)? $name will be age $($fight.age), $($fight.record), with `$$(([double]$fight.cash).ToString('N0',[Globalization.CultureInfo]::InvariantCulture)). You can undo it."}
        'rematchUndo'{$undo=Get-ModRematchUndo $script:guiRoot $Slot $view.info;"Undo the rematch? $name goes back to age $($undo.info.age), $($undo.info.record), with `$$($undo.info.cash.ToString('N0',[Globalization.CultureInfo]::InvariantCulture)). Anything played since the rematch is replaced."}
        'look'{if(Test-ModSpecialName $Boxer){"Give $name the look of ${Boxer}? This look follows the name, so your career boxer is renamed $Boxer. You can undo it."}}
        default{''}
    }
}
function Start-ModCheatAction([string]$Action,[double]$Amount=0,[string]$Slot='',[string]$Boxer=''){
    if($null -ne $script:guiJob -or $script:guiMountingEditor){return}
    try{
        $isLook=($Action -in @('look','lookUndo'))
        if(!$isLook){if(!$script:guiCheatsUnlocked){return};$Slot=[string]$script:guiCheatSlots.SelectedItem}
        Assert-ModCheatClosed $script:guiRoot
        if($Action -notin @('ageMineOff','ageOthersOn','ageOthersOff') -and !$Slot){throw 'Select a valid career save.'}
        $title='Cheats';if($isLook){$title='Import Look to Career'}
        $question=[string](Get-ModCheatQuestion $Action $Slot $Boxer)
        if($question -and !(Confirm-ModAsk $question $title)){return}
        $script:guiJobKey='cheat';$script:guiJobLabel='Career change: '+$Action
        $script:guiActivityLabel.Text='Applying the change. Keep Bruisers closed.'
        $argsToPass=@('-GameRoot',$script:guiRoot,'-Action',$Action)
        if($Slot){$argsToPass+=@('-Slot',$Slot)}
        if($Amount){$argsToPass+=@('-Amount',([string][int]$Amount))}
        if($Boxer){$argsToPass+=@('-Boxer',$Boxer)}
        $script:guiJob=Start-ModHiddenScript (Join-Path $PSScriptRoot 'Cheats.ps1') $argsToPass
        Set-ModDashboardBusy $true
    }catch{
        Write-ModLog ('Request stopped: '+$_.Exception.Message) 'WARN'
        Show-ModNotice ($_.Exception.Message) 'Tae''s Enhanced Bruiser2D'
        if($null -eq $script:guiJob){Set-ModDashboardBusy $false}
    }
}
$script:guiCheatSlots.Add_SelectedIndexChanged({if(!$script:guiRefreshingCheats){Update-ModCheatReadout}})
$script:guiCheatRefresh.Add_Click({Refresh-ModCheatPanel})
Update-ModCheatHoldLook
