# Visual dashboard. The original launcher remains the action dispatcher.
$ErrorActionPreference='Stop'
if(!(Get-Command Trace-ModGuiStartup -ErrorAction SilentlyContinue)){
    function Trace-ModGuiStartup([string]$Message){}
}
Trace-ModGuiStartup 'Loading launcher dependencies'
Remove-Item Env:\TAE_ROSTER_GUI -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'GameControl.ps1')
. (Join-Path $PSScriptRoot 'GuiTheme.ps1')
. (Join-Path $PSScriptRoot 'GuiProcess.ps1')
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
. (Join-Path $PSScriptRoot 'UpdateCore.ps1')
. (Join-Path $PSScriptRoot 'MigrationCore.ps1')
Start-ModSessionLog
$script:guiJob=$null
$script:guiUpdateJob=$null
$script:guiUpdateStarted=[DateTime]::MinValue
$script:guiUpdateAutomatic=$false
$script:guiUpdateReleaseUrl=''
$script:guiUpdateVersion=''
$script:guiUpdateAutoFlag=Join-Path $script:ModRoot 'updates-auto-install.flag'
$script:guiUpdateAttempt=Join-Path $script:ModRoot 'update-last-attempt.txt'
$script:guiInstallingUpdate=$false
$script:guiUpdateDisabledFlag=Join-Path $script:ModRoot 'updates-disabled.flag'
$script:guiRefreshingCheats=$false
$script:guiGameState='Unknown'
$script:guiJobLabel=''
$script:guiJobKey=''
$script:guiInlineModule=$null
$script:guiInlineState=$null
$script:guiInlineRevision=0
$script:guiMountingEditor=$false
$script:guiGameCard=$null
$script:guiSessionCard=$null
$script:guiCustomGrid=$null
$script:guiCustomInventory=@()
$script:guiActionButtons=New-Object 'System.Collections.Generic.List[object]'
$script:guiRoot=[IO.Path]::GetFullPath((Join-Path $script:ModRoot '..\..'))
Assert-ModFolderMigration $script:guiRoot
$script:guiLogLength=-1
$script:guiLastStatus=[DateTime]::MinValue
Trace-ModGuiStartup 'Creating dashboard form'
$script:guiDashboard=New-ModGuiForm 'Launcher' 1180 760
$form=$script:guiDashboard
$form.MinimumSize=[System.Drawing.Size]::new(1100,690)
$form.AutoScaleMode=[System.Windows.Forms.AutoScaleMode]::Dpi
$form.SuspendLayout()
function Place-ModWidget($Parent,$Widget,[int]$X,[int]$Y,[int]$W,[int]$H,[System.Windows.Forms.AnchorStyles]$Anchor){
    $Widget.Dock=[System.Windows.Forms.DockStyle]::None
    $Widget.Location=[System.Drawing.Point]::new($X,$Y)
    $Widget.Size=[System.Drawing.Size]::new($W,$H)
    $Widget.Anchor=$Anchor
    $Parent.Controls.Add($Widget)
}
$tl=[System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left
$tr=[System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Right
$bl=[System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left
$br=[System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
$tlr=$tl -bor [System.Windows.Forms.AnchorStyles]::Right
$tlb=$tl -bor [System.Windows.Forms.AnchorStyles]::Bottom
$all=$tlr -bor [System.Windows.Forms.AnchorStyles]::Bottom
$brandImage=$null
$logoPath=Join-Path $PSScriptRoot 'BruiserLogo.png'
try{
    if(Test-Path -LiteralPath $logoPath -PathType Leaf){
        $stream=[IO.File]::OpenRead($logoPath)
        try{$source=[System.Drawing.Image]::FromStream($stream);try{$brandImage=[System.Drawing.Bitmap]::new($source)}finally{$source.Dispose()}}finally{$stream.Dispose()}
        $logoBox=New-Object System.Windows.Forms.PictureBox
        $logoBox.Image=$brandImage;$logoBox.SizeMode=[System.Windows.Forms.PictureBoxSizeMode]::Zoom
        Place-ModWidget $form $logoBox 20 13 44 44 $tl
    }
}catch{Trace-ModGuiStartup ('Logo not available: '+$_.Exception.Message)}
$title=New-ModGuiLabel 'Bruiser Enhanced' 14 -Bold
$title.Font=[System.Drawing.Font]::new('Segoe UI',14,[System.Drawing.FontStyle]::Bold)
$title.AutoSize=$false
Place-ModWidget $form $title 72 18 199 37 $tl
$script:guiPages=@{}
$script:guiNavButtons=@{}
$script:guiActivePage=''
function Switch-ModDashboardPage([string]$Name){
    if(!$script:guiPages.ContainsKey($Name)){return}
    $script:guiActivePage=$Name
    foreach($key in $script:guiPages.Keys){
        $selected=($key -eq $Name)
        $script:guiPages[$key].Visible=$selected
        $nav=$script:guiNavButtons[$key]
        $nav.FlatAppearance.BorderSize=0
        if($selected){
            $nav.BackColor=$script:ModGuiAccent;$nav.ForeColor=$script:ModGuiAccentInk
            $nav.FlatAppearance.MouseOverBackColor=$script:ModGuiAccent
            $nav.FlatAppearance.MouseDownBackColor=$script:ModGuiAccent
        }else{
            $nav.BackColor=$script:ModGuiPaper;$nav.ForeColor=$script:ModGuiMuted
            $nav.FlatAppearance.MouseOverBackColor=$script:ModGuiSurface
            $nav.FlatAppearance.MouseDownBackColor=$script:ModGuiSurface
        }
        if($selected){$script:guiPages[$key].BringToFront()}
    }
    if($null -ne $script:guiGameCard){$script:guiGameCard.Visible=($Name -ne 'Custom')}
    if($null -ne $script:guiSessionCard){$script:guiSessionCard.Visible=($Name -ne 'Custom')}
    if($Name -eq 'Cheats' -and $null -ne $script:guiCheatSlots){Refresh-ModCheatPanel}
    if($Name -eq 'Custom' -and $null -ne $script:guiCustomGrid -and $null -eq $script:guiJob){
        Refresh-ModCustomInventory
        [void](Ensure-ModInlineCreator)
    }
}
$navEntries=@(
    [pscustomobject]@{name='Overview';label='Overview';x=275;w=106},
    [pscustomobject]@{name='Roster';label='Roster';x=385;w=90},
    [pscustomobject]@{name='Custom';label='Custom Roster';x=479;w=140},
    [pscustomobject]@{name='Tools';label='Game & Tools';x=623;w=136},
    [pscustomobject]@{name='Cheats';label='Cheats';x=763;w=84}
)
foreach($entry in $navEntries){
    $button=New-ModGuiButton $entry.label
    $button.AutoSize=$false
    $button.MinimumSize=[System.Drawing.Size]::new(78,36)
    $button.UseMnemonic=$false
    $button.Tag=$entry.name
    $button.FlatAppearance.BorderSize=0
    Place-ModWidget $form $button $entry.x 19 $entry.w 36 $tl
    $button.Add_Click({param($sender,$e);Switch-ModDashboardPage ([string]$sender.Tag)})
    $script:guiNavButtons[$entry.name]=$button
}
$cmd=New-ModGuiButton 'Legacy CMD Launcher';$cmd.AutoSize=$false
Place-ModWidget $form $cmd 948 19 212 38 $tr
[void]$script:guiActionButtons.Add($cmd)
$divider=New-Object System.Windows.Forms.Panel;$divider.BackColor=$script:ModGuiLine
Place-ModWidget $form $divider 0 72 1180 1 $tlr

function New-ModLauncherTab([string]$Name,[string]$Heading,[string]$Description){
    $page=New-Object System.Windows.Forms.Panel
    $page.BackColor=$script:ModGuiPaper
    $page.AutoScroll=$true
    $page.Tag=0
    Place-ModWidget $form $page 20 88 700 596 $tlb
    $page.Visible=$false
    $head=New-ModGuiLabel $Heading 22 -Bold;$head.AutoSize=$false;$head.UseMnemonic=$false
    Place-ModWidget $page $head 0 3 670 39 $tl
    $sub=New-ModGuiLabel $Description 10 -Muted;$sub.AutoSize=$false
    Place-ModWidget $page $sub 0 45 670 26 $tl
    $script:guiPages[$Name]=$page
    return $page
}
function Add-ModActionCard($Grid,[string]$Key,[string]$Title,[string]$Description,[switch]$Primary,[int]$StartY=83){
    $index=[int]$Grid.Tag
    $y=$StartY+($index*76)
    $card=New-Object System.Windows.Forms.Panel
    $card.BackColor=$script:ModGuiSurface
    $card.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
    Place-ModWidget $Grid $card 0 $y 674 68 $tl
    if($Key -eq '7'){
        # Separate labels make only the warning suffix red.
        $label=New-ModGuiLabel 'Hot Reload' 11 -Bold;$label.AutoSize=$false
        $titleWidth=$label.PreferredSize.Width+3
        Place-ModWidget $card $label 13 5 $titleWidth 23 $tl
        $warning=New-ModGuiLabel '(Experimental)' 11 -Bold;$warning.AutoSize=$false
        $warning.ForeColor=[System.Drawing.Color]::FromArgb(244,99,103)
        Place-ModWidget $card $warning (13+$titleWidth) 5 220 23 $tl
    }else{
        $label=New-ModGuiLabel $Title 11 -Bold;$label.AutoSize=$false;$label.UseMnemonic=$false
        Place-ModWidget $card $label 13 5 447 23 $tl
    }
    $detail=New-ModGuiLabel $Description 9 -Muted;$detail.AutoSize=$false;$detail.UseMnemonic=$false
    Place-ModWidget $card $detail 13 30 447 34 $tl
    $actionText=switch($Key){
        '1'{'Install / Update'} '9'{'Open Editor'} '3'{'Load Folder'} '4'{'Load & Play'}
        '7'{'Hot Reload'} '2'{'Restore'} '10'{'Apply Roster'} '11'{'Apply Custom'}
        '12'{'Prepare Fight'} '14'{'Restore Career'} '5'{'Start / Restart'}
        '6'{'Close Game'} '13'{'Select JSON'} default{'Open'}
    }
    $button=New-ModGuiButton $actionText -Primary:$Primary
    $button.AutoSize=$false
    $button.Tag=[pscustomobject]@{key=$Key;label=$Title}
    Place-ModWidget $card $button 480 15 177 38 $tl
    $button.Add_Click({param($sender,$e);Start-ModDashboardAction $sender.Tag.key $sender.Tag.label})
    [void]$script:guiActionButtons.Add($button)
    $Grid.Tag=$index+1
    $Grid.AutoScrollMinSize=[System.Drawing.Size]::new(0,($y+77))
}
# Overview is an in-app guide, not a command menu.
function Add-ModOverviewRow($Page,[int]$Y,[int]$Height,[string]$Feature,[string]$Description,[switch]$Experimental){
    $row=New-Object System.Windows.Forms.Panel
    $row.BackColor=$script:ModGuiSurface;$row.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
    Place-ModWidget $Page $row 0 $Y 674 $Height $tl
    $name=New-ModGuiLabel $Feature 11 -Bold;$name.AutoSize=$false;$name.UseMnemonic=$false
    Place-ModWidget $row $name 12 8 162 48 $tl
    if($Experimental){
        $warn=New-ModGuiLabel '(Experimental)' 9 -Bold;$warn.ForeColor=[System.Drawing.Color]::FromArgb(244,99,103);$warn.AutoSize=$false
        Place-ModWidget $row $warn 12 47 162 21 $tl
    }
    $detail=New-ModGuiLabel $Description 10 -Muted;$detail.UseMnemonic=$false;$detail.AutoSize=$false
    Place-ModWidget $row $detail 181 8 480 ($Height-16) $tl
}
Trace-ModGuiStartup 'Creating overview, roster, custom roster and game navigation pages'
$overview=New-ModLauncherTab 'Overview' 'Bruiser Enhanced Roster' 'An unofficial roster expansion, original fighter creator and career toolkit.'
$intro=New-ModGuiLabel 'Start in Roster to install the enhancement, or go straight to Custom Roster to design your own boxer. Build original fighters or recreate favorites such as Kimbo Slice and Jake Paul, tune their stats and appearance, then save and import them. Optional career tools and cheats are separate from the standard Quick Play roster.' 10
$intro.AutoSize=$false;$intro.UseMnemonic=$false
Place-ModWidget $overview $intro 0 78 674 103 $tl
$disclaimer=New-ModGuiLabel 'Unofficial fan-made mod. Not affiliated with, endorsed by, or sponsored by the Bruisers development team.' 10 -Bold
$disclaimer.AutoSize=$false;$disclaimer.ForeColor=$script:ModGuiMuted
Place-ModWidget $overview $disclaimer 0 184 674 42 $tl
$featureHeader=New-ModGuiLabel 'Feature' 10 -Bold;$featureHeader.AutoSize=$false
Place-ModWidget $overview $featureHeader 12 234 162 22 $tl
$descHeader=New-ModGuiLabel 'What You Can Do' 10 -Bold;$descHeader.AutoSize=$false
Place-ModWidget $overview $descHeader 181 234 480 22 $tl
Add-ModOverviewRow $overview 260 92 'Enhanced Roster' '116 existing fighter name labels updated; 60 bundled default custom presets including Mike Tyson, Muhammad Ali, Canelo Alvarez and Kimbo Slice. Quick Play combat stats remain unchanged.'
Add-ModOverviewRow $overview 358 101 'Custom Roster' 'Create your own boxers from scratch, edit or duplicate profiles, and tune six skills (0-25), boxing IQ, physique, style, personality and gear. Save directly to CustomBoxers from either the GUI or Legacy CMD creator.'
Add-ModOverviewRow $overview 465 88 'Folder Import' 'Load one or multiple JSON profiles, apply approved edits to eligible tracked fighters, or remove eligible missing profiles. Load Folder leaves Bruisers closed; Load & Play syncs and verifies before restarting.'
Add-ModOverviewRow $overview 559 102 'Career Mode' 'Standard 60-NPC ladders support 89 ranked conversions (50 professional, 39 bare-knuckle). Preview or shuffle the top ten from 30 curated elite profiles; use a compatible external career roster or refresh an eligible early amateur opponent. Player progression is preserved.'
Add-ModOverviewRow $overview 667 86 'Game & Tools' 'Start or safely restart Bruisers through Steam, request normal closure, repair exported roster names, access CustomBoxers and review session activity. Legacy CMD remains available as an optional fallback.'
Add-ModOverviewRow $overview 759 82 'Cheats' 'Optional career cash and skill-point bonuses, plus experimental free punches. Close the game to apply or restore; recovery copies are kept.'
$overview.AutoScrollMinSize=[System.Drawing.Size]::new(0,851)

$roster=New-ModLauncherTab 'Roster' 'Roster & Career Manager' 'Install the enhanced game roster and configure optional career opponents.'
Add-ModActionCard $roster '1' 'Enhanced Roster' "60 presets: Mike Tyson, Muhammad Ali, Kimbo Slice, Canelo.`n116 existing names updated; Quick Play stats unchanged." -Primary
Add-ModActionCard $roster '2' 'Revert / Uninstall' "Restore original game files, roster or eligible career backups.`nYour custom JSONs and backups are kept."
$careerHeader=New-ModGuiLabel 'Career Management' 14 -Bold;$careerHeader.AutoSize=$false
Place-ModWidget $roster $careerHeader 0 237 670 32 $tl
$roster.Tag=0
Add-ModActionCard $roster '10' 'Enhanced Career Roster' "89 ranked conversions on a standard save: 50 pro, 39 bare-knuckle.`n30 elite profiles: Tyson, Ali, Crawford and more." -Primary -StartY 274
Add-ModActionCard $roster '11' 'Custom Career Roster' "Use a compatible external roster (60+ recognized fighters,`n10+ eligible elites). Preview and confirm before editing a save." -StartY 274
Add-ModActionCard $roster '12' 'Early Amateur Fight' "Refresh an eligible generated opponent in fights 1-3.`nKeeps existing opponent skill budgets and career progress." -StartY 274
Add-ModActionCard $roster '14' 'Restore Original Career' "Restore an unchanged tracked career from its verified backup.`nPlayed or edited saves are protected from automatic rollback." -StartY 274

$custom=New-ModLauncherTab 'Custom' 'Custom Roster' 'Browse, create, edit and sync your fighters in one workspace.'
$custom.Size=[System.Drawing.Size]::new(1140,596);$custom.Anchor=$all;$custom.AutoScroll=$false
$customBrowse=New-ModGuiButton 'Browse Game Folder';$customBrowse.AutoSize=$false
Place-ModWidget $custom $customBrowse 955 4 176 38 $tr
[void]$script:guiActionButtons.Add($customBrowse)
$customBrowse.Add_Click({Select-ModGameFolder})
$inventoryPanel=New-Object System.Windows.Forms.Panel
$inventoryPanel.BackColor=$script:ModGuiSurface;$inventoryPanel.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $custom $inventoryPanel 0 83 360 513 $tlb
$inventoryTitle=New-ModGuiLabel 'Fighter Profiles' 12 -Bold;$inventoryTitle.AutoSize=$false
Place-ModWidget $inventoryPanel $inventoryTitle 12 7 336 26 $tl
$script:guiInventoryStatus=New-ModGuiLabel 'Select this tab to load the CustomBoxers folder.' 9 -Muted
$script:guiInventoryStatus.AutoSize=$false;$script:guiInventoryStatus.AutoEllipsis=$true
Place-ModWidget $inventoryPanel $script:guiInventoryStatus 12 34 336 24 $tl
$script:guiCustomGrid=New-Object System.Windows.Forms.DataGridView
$grid=$script:guiCustomGrid
$grid.ReadOnly=$true;$grid.AllowUserToAddRows=$false;$grid.AllowUserToDeleteRows=$false
$grid.AllowUserToResizeRows=$false;$grid.AllowUserToOrderColumns=$false
$grid.RowHeadersVisible=$false;$grid.MultiSelect=$false
$grid.SelectionMode=[System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect
$grid.AutoSizeColumnsMode=[System.Windows.Forms.DataGridViewAutoSizeColumnsMode]::Fill
$grid.AutoSizeRowsMode=[System.Windows.Forms.DataGridViewAutoSizeRowsMode]::None
$grid.RowTemplate.Height=26
$grid.BackgroundColor=$script:ModGuiInput;$grid.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
$grid.GridColor=$script:ModGuiLine;$grid.EnableHeadersVisualStyles=$false
$grid.ColumnHeadersDefaultCellStyle.BackColor=$script:ModGuiSurface
$grid.ColumnHeadersDefaultCellStyle.ForeColor=$script:ModGuiInk
$grid.ColumnHeadersDefaultCellStyle.Font=[System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
$grid.DefaultCellStyle.BackColor=$script:ModGuiInput;$grid.DefaultCellStyle.ForeColor=$script:ModGuiInk
$grid.DefaultCellStyle.SelectionBackColor=$script:ModGuiAccent;$grid.DefaultCellStyle.SelectionForeColor=$script:ModGuiAccentInk
$grid.DefaultCellStyle.Font=[System.Drawing.Font]::new('Segoe UI',9)
[void]$grid.Columns.Add('fighter','Fighter')
[void]$grid.Columns.Add('skill','Skill')
[void]$grid.Columns.Add('file','Source File')
$grid.Columns[0].FillWeight=42;$grid.Columns[1].FillWeight=18;$grid.Columns[2].FillWeight=40
foreach($column in $grid.Columns){$column.SortMode=[System.Windows.Forms.DataGridViewColumnSortMode]::NotSortable}
Place-ModWidget $inventoryPanel $grid 12 62 336 175 $tlb
$newBoxer=New-ModGuiButton 'New Boxer' -Primary;$newBoxer.AutoSize=$false
$script:guiEditSelected=New-ModGuiButton 'Edit Selected';$script:guiEditSelected.AutoSize=$false;$script:guiEditSelected.Enabled=$false
$script:guiDuplicateSelected=New-ModGuiButton 'Duplicate';$script:guiDuplicateSelected.AutoSize=$false;$script:guiDuplicateSelected.Enabled=$false
$refreshProfiles=New-ModGuiButton 'Refresh';$refreshProfiles.AutoSize=$false
$openProfiles=New-ModGuiButton 'Open Folder';$openProfiles.AutoSize=$false
Place-ModWidget $inventoryPanel $newBoxer 12 244 161 38 $bl
Place-ModWidget $inventoryPanel $script:guiEditSelected 184 244 164 38 $bl
Place-ModWidget $inventoryPanel $script:guiDuplicateSelected 12 287 161 38 $bl
Place-ModWidget $inventoryPanel $refreshProfiles 184 287 164 38 $bl
Place-ModWidget $inventoryPanel $openProfiles 12 330 336 38 $bl
$syncHeader=New-ModGuiLabel 'Game Sync' 11 -Bold;$syncHeader.AutoSize=$false
Place-ModWidget $inventoryPanel $syncHeader 12 375 336 26 $bl
$load=New-ModGuiButton 'Load Folder';$load.AutoSize=$false;$load.Tag=[pscustomobject]@{key='3';label='Load CustomBoxers Folder'}
$loadPlay=New-ModGuiButton 'Load & Play' -Primary;$loadPlay.AutoSize=$false;$loadPlay.Tag=[pscustomobject]@{key='4';label='Load Folder & Start'}
$hot=New-ModGuiButton 'Hot Reload';$hot.AutoSize=$false;$hot.Tag=[pscustomobject]@{key='7';label='Hot Reload (Experimental)'}
$hotWarning=New-ModGuiLabel '(Experimental)' 10 -Bold;$hotWarning.AutoSize=$false;$hotWarning.ForeColor=[System.Drawing.Color]::FromArgb(244,99,103)
Place-ModWidget $inventoryPanel $load 12 404 161 38 $bl
Place-ModWidget $inventoryPanel $loadPlay 184 404 164 38 $bl
Place-ModWidget $inventoryPanel $hot 12 447 161 38 $bl
Place-ModWidget $inventoryPanel $hotWarning 184 455 164 24 $bl
foreach($button in @($load,$loadPlay,$hot)){$button.Add_Click({param($sender,$e);Start-ModDashboardAction $sender.Tag.key $sender.Tag.label})}
foreach($button in @($newBoxer,$script:guiEditSelected,$script:guiDuplicateSelected,$refreshProfiles,$openProfiles,$load,$loadPlay,$hot)){[void]$script:guiActionButtons.Add($button)}
$newBoxer.Add_Click({Start-ModDashboardAction '9' 'Boxer Creator'})
$script:guiEditSelected.Add_Click({Open-ModNativeCreator 'Edit'})
$script:guiDuplicateSelected.Add_Click({Open-ModNativeCreator 'Duplicate'})
$refreshProfiles.Add_Click({Refresh-ModCustomInventory})
$openProfiles.Add_Click({Open-ModCustomFolder})
$script:guiInlineHost=New-Object System.Windows.Forms.Panel
$script:guiInlineHost.BackColor=$script:ModGuiSurface
$script:guiInlineHost.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $custom $script:guiInlineHost 372 83 768 513 $all
$script:guiInlinePlaceholder=New-ModGuiLabel 'Select a game folder or choose New Boxer to initialize the inline editor.' 12 -Muted
$script:guiInlinePlaceholder.AutoSize=$false;$script:guiInlinePlaceholder.Dock='Fill'
$script:guiInlinePlaceholder.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
$script:guiInlineHost.Controls.Add($script:guiInlinePlaceholder)

$tools=New-ModLauncherTab 'Tools' 'Game & Tools' 'Control Bruisers, repair exports, or review the session activity.'
Add-ModActionCard $tools '5' 'Start / Restart Bruisers' "Launch via Steam, or request a normal close before restarting.`nAttempts windowed startup when the game's settings allow." -Primary
Add-ModActionCard $tools '6' 'Close Bruisers' "Save and return to the game main menu before confirming.`nRequests normal closure; does not force-kill the game."
Add-ModActionCard $tools '13' 'Repair Exported Roster' "Choose an exported roster JSON to repair known name labels.`nWrites a corrected copy without overwriting the original."
$guideButton=New-ModGuiButton 'Open Release Guide';$guideButton.AutoSize=$false
Place-ModWidget $tools $guideButton 0 322 674 42 $tl
$guideButton.Add_Click({
    try{Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+(Join-Path $script:ModRoot 'README.txt')+'"') -ErrorAction Stop}
    catch{[void][System.Windows.Forms.MessageBox]::Show($form,'Open README.txt beside Enhanced Roster.bat.','Release Guide','OK','Information')}
})
$updateHeader=New-ModGuiLabel 'Launcher Updates' 11 -Bold;$updateHeader.AutoSize=$false
Place-ModWidget $tools $updateHeader 0 377 674 28 $tl
$script:guiUpdateCheck=New-ModGuiButton 'Check for Updates';$script:guiUpdateCheck.AutoSize=$false
Place-ModWidget $tools $script:guiUpdateCheck 0 409 218 42 $tl
$script:guiUpdateOpen=New-ModGuiButton 'View GitHub Release';$script:guiUpdateOpen.AutoSize=$false;$script:guiUpdateOpen.Enabled=$false
Place-ModWidget $tools $script:guiUpdateOpen 230 409 218 42 $tl
$script:guiUpdateInstall=New-ModGuiButton 'Install Update' -Primary
$script:guiUpdateInstall.AutoSize=$false;$script:guiUpdateInstall.Enabled=$false
Place-ModWidget $tools $script:guiUpdateInstall 460 409 214 42 $tl
$script:guiUpdateInstall.Add_Click({Start-ModUpdateInstall})
$script:guiUpdateStatus=New-ModGuiLabel 'Check from any tab using the bottom bar. New releases can be installed when Bruisers is closed.' 10 -Muted
$script:guiUpdateStatus.AutoSize=$false
Place-ModWidget $tools $script:guiUpdateStatus 0 459 674 46 $tl
$autoUpdate=New-Object System.Windows.Forms.CheckBox;$autoUpdate.Text='Check on startup';$autoUpdate.ForeColor=$script:ModGuiInk
$autoUpdate.AutoSize=$false;$autoUpdate.Checked=!(Test-Path -LiteralPath $script:guiUpdateDisabledFlag -PathType Leaf -ErrorAction SilentlyContinue)
Place-ModWidget $tools $autoUpdate 0 508 674 30 $tl
$autoUpdate.Add_CheckedChanged({
    param($sender,$e)
    try{
        if($sender.Checked){if(Test-Path -LiteralPath $script:guiUpdateDisabledFlag -PathType Leaf){Remove-Item -LiteralPath $script:guiUpdateDisabledFlag -Force -ErrorAction Stop}}
        else{[IO.File]::WriteAllText($script:guiUpdateDisabledFlag,'Automatic update checking disabled.')}
    }catch{[void][System.Windows.Forms.MessageBox]::Show($form,'Could not save the update preference. Check folder permissions.','Launcher Updates','OK','Warning')}
})
$script:guiUpdateCheck.Add_Click({Start-ModUpdateCheck})
$script:guiUpdateOpen.Add_Click({
    if($script:guiUpdateReleaseUrl -cmatch '^https://github\.com/[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_][A-Za-z0-9_.-]{0,99}/releases/tag/v[0-9]+\.[0-9]+\.[0-9]+$'){
        try{Start-Process -FilePath $script:guiUpdateReleaseUrl -ErrorAction Stop}
        catch{[void][System.Windows.Forms.MessageBox]::Show($form,'Could not open the default browser. Open the repository Releases page manually.','Launcher Updates','OK','Warning')}
    }
})
$autoInstall=New-Object System.Windows.Forms.CheckBox;$autoInstall.Text='Automatically install newer releases on startup when safe';$autoInstall.ForeColor=$script:ModGuiInk
$autoInstall.AutoSize=$false;$autoInstall.Checked=Test-Path -LiteralPath $script:guiUpdateAutoFlag -PathType Leaf -ErrorAction SilentlyContinue
Place-ModWidget $tools $autoInstall 0 543 674 30 $tl
$autoInstall.Add_CheckedChanged({
    param($sender,$e)
    try{
        if($sender.Checked){[IO.File]::WriteAllText($script:guiUpdateAutoFlag,'Automatic launcher updates enabled.')}
        elseif(Test-Path -LiteralPath $script:guiUpdateAutoFlag -PathType Leaf){Remove-Item -LiteralPath $script:guiUpdateAutoFlag -Force -ErrorAction Stop}
    }catch{[void][System.Windows.Forms.MessageBox]::Show($form,'Could not save automatic installation preference.','Launcher Updates','OK','Warning')}
})
$tools.AutoScrollMinSize=[System.Drawing.Size]::new(0,590)
# Cheats are isolated from roster edits and run in the existing background worker.
$cheats=New-ModLauncherTab 'Cheats' 'Cheats' 'Optional single-player bonuses. Save and close Bruisers before making changes.'
$slotLabel=New-ModGuiLabel 'Career Save' 11 -Bold;$slotLabel.AutoSize=$false
Place-ModWidget $cheats $slotLabel 0 82 136 29 $tl
$script:guiCheatSlots=New-Object System.Windows.Forms.ComboBox
$script:guiCheatSlots.DropDownStyle='DropDownList'
Set-ModGuiInputTheme $script:guiCheatSlots
Place-ModWidget $cheats $script:guiCheatSlots 145 81 380 32 $tl
$cheatRefresh=New-ModGuiButton 'Refresh';$cheatRefresh.AutoSize=$false
Place-ModWidget $cheats $cheatRefresh 538 77 136 38 $tl
[void]$script:guiActionButtons.Add($cheatRefresh)
$script:guiCheatReadout=New-ModGuiLabel 'Select an existing career slot.' 10 -Muted
$script:guiCheatReadout.AutoSize=$false
Place-ModWidget $cheats $script:guiCheatReadout 0 123 674 44 $tl
$script:guiCheatButtons=@{}
function Add-ModCheatCard([int]$Y,[string]$Prefix,[string]$Title,[string]$Detail,[switch]$Experimental){
    $card=New-Object System.Windows.Forms.Panel
    $card.BackColor=$script:ModGuiSurface;$card.BorderStyle='FixedSingle'
    Place-ModWidget $cheats $card 0 $Y 674 130 $tl
    $titleLabel=New-ModGuiLabel $Title 12 -Bold;$titleLabel.AutoSize=$false
    Place-ModWidget $card $titleLabel 12 7 460 26 $tl
    if($Experimental){
        $warning=New-ModGuiLabel 'Experimental' 10 -Bold;$warning.ForeColor=[System.Drawing.Color]::FromArgb(244,99,103)
        Place-ModWidget $card $warning 528 9 130 24 $tl
    }
    $detailLabel=New-ModGuiLabel $Detail 9 -Muted;$detailLabel.AutoSize=$false;$detailLabel.UseMnemonic=$false
    Place-ModWidget $card $detailLabel 12 37 649 43 $tl
    $enable=New-ModGuiButton 'Enable' -Primary;$enable.AutoSize=$false;$enable.Tag=$Prefix+'On'
    $disable=New-ModGuiButton 'Disable / Restore';$disable.AutoSize=$false;$disable.Tag=$Prefix+'Off'
    Place-ModWidget $card $enable 12 85 144 36 $tl
    Place-ModWidget $card $disable 165 85 192 36 $tl
    foreach($b in @($enable,$disable)){
        $script:guiCheatButtons[$b.Tag]=$b
        [void]$script:guiActionButtons.Add($b)
        $b.Add_Click({param($sender,$e);Start-ModCheatAction ([string]$sender.Tag)})
    }
    if(!$Experimental){
        $keep=New-ModGuiButton 'Keep Current Progress';$keep.AutoSize=$false;$keep.Tag=$Prefix+'Keep'
        Place-ModWidget $card $keep 366 85 294 36 $tl
        $script:guiCheatButtons[$keep.Tag]=$keep;[void]$script:guiActionButtons.Add($keep)
        $keep.Add_Click({param($sender,$e);Start-ModCheatAction ([string]$sender.Tag)})
    }else{
        $script:guiStaminaStatus=New-ModGuiLabel 'Checking patch...' 10 -Bold;$script:guiStaminaStatus.AutoSize=$false
        Place-ModWidget $card $script:guiStaminaStatus 370 91 282 28 $tl
    }
}
Add-ModCheatCard 171 'cash' 'Career Money - $100 Million' 'Raises the selected career balance to at least $100,000,000. Apply again after clearing the receipt. Disable restores the previous amount only if it has not changed.'
Add-ModCheatCard 309 'skill' 'Career Training - 100 Skill Points' 'Raises available skill points to at least 100; spend them normally in Career. Restore only before the points change, or keep the current progress.'
Add-ModCheatCard 447 'stamina' 'Free Punches / Stamina' 'Experimental: sets the player punch-stamina multiplier to zero on the inspected build. Movement, damage and long-term stamina may still drain. Disable before roster install, import or hot reload.' -Experimental
$cheats.AutoScrollMinSize=[System.Drawing.Size]::new(0,590)
function Set-ModCheatReadoutFailure([string]$Message){
    $script:guiCheatReadout.Text='Cheats could not be refreshed. Check session activity and select Refresh.'
    foreach($button in $script:guiCheatButtons.Values){$button.Enabled=$false}
    if($script:guiStaminaStatus){$script:guiStaminaStatus.Text='Patch: Unavailable'}
    Write-ModLog ('Cheats refresh stopped: '+$Message) 'WARN'
}
function Refresh-ModCheatPanel {
    if($null -ne $script:guiJob -or $script:guiRefreshingCheats){return}
    $old=[string]$script:guiCheatSlots.SelectedItem
    $script:guiRefreshingCheats=$true
    $script:guiCheatSlots.BeginUpdate()
    try{
        $script:guiCheatSlots.Items.Clear()
        foreach($slot in @(Get-ModCareerCheatSlots)){[void]$script:guiCheatSlots.Items.Add($slot.Name)}
        if($script:guiCheatSlots.Items.Contains($old)){$script:guiCheatSlots.SelectedItem=$old}
        elseif($script:guiCheatSlots.Items.Count -gt 0){$script:guiCheatSlots.SelectedIndex=0}
    }catch{
        Set-ModCheatReadoutFailure $_.Exception.Message
        return
    }finally{
        $script:guiCheatSlots.EndUpdate()
        $script:guiRefreshingCheats=$false
    }
    Update-ModCheatReadout
}
function Update-ModCheatReadout {
    if($script:guiRefreshingCheats){return}
    try{
        $slot=[string]$script:guiCheatSlots.SelectedItem
        $script:guiCheatReadout.Text='No valid career slot found. Create a career in Bruisers first.'
        $hasSlot=$false
        if($slot){
            try{
                $file=@(Get-ModCareerCheatSlots | Where-Object {$_.Name -ceq $slot})
                if($file.Count -eq 1){
                    $raw=[IO.File]::ReadAllText($file[0].FullName)
                    $cash=Get-ModCheatScalar $raw 'cash';$points=Get-ModCheatScalar $raw 'skillPoints'
                    $script:guiCheatReadout.Text=('Current cash: $'+$cash.Value.ToString('N0')+'   |   Available skill points: '+$points.Value.ToString('N0'))
                    $hasSlot=$true
                }
            }catch{$script:guiCheatReadout.Text='Career slot could not be validated.';Write-ModLog ('Career slot preview: '+$_.Exception.Message) 'WARN'}
        }
        $state=Get-ModStaminaPatchState (Join-Path $script:guiRoot 'data.win')
        if($script:guiStaminaStatus){$script:guiStaminaStatus.Text='Patch: '+$state}
        $dir=Get-ModCheatBackupDir $script:guiRoot
        $canChange=($script:guiGameState -eq 'Closed' -and $null -eq $script:guiJob)
        if(!$canChange){$script:guiCheatReadout.Text+='  |  Close Bruisers to change cheats.'}
        foreach($prefix in @('cash','skill')){
            $field=if($prefix -eq 'cash'){'cash'}else{'skillPoints'}
            $receipt=$false
            if($hasSlot){$receipt=Test-Path -LiteralPath (Get-ModCheatReceiptPath $dir $slot $field) -PathType Leaf}
            $script:guiCheatButtons[$prefix+'On'].Enabled=($hasSlot -and !$receipt -and $canChange)
            $script:guiCheatButtons[$prefix+'Off'].Enabled=($hasSlot -and $receipt -and $canChange)
            $script:guiCheatButtons[$prefix+'Keep'].Enabled=($hasSlot -and $receipt -and $canChange)
        }
        $script:guiCheatButtons['staminaOn'].Enabled=($state -eq 'Off' -and $canChange)
        $script:guiCheatButtons['staminaOff'].Enabled=($state -eq 'On' -and $canChange)
    }catch{Set-ModCheatReadoutFailure $_.Exception.Message}
}
function Start-ModCheatAction([string]$Action){
    if($null -ne $script:guiJob -or $script:guiMountingEditor){return}
    try{
        Assert-ModCheatClosed $script:guiRoot
        $slot=[string]$script:guiCheatSlots.SelectedItem
        if($Action -notlike 'stamina*' -and !$slot){throw 'Select a valid career save.'}
        $message=if($Action -like '*Keep'){'Keep the current value and clear the restoration receipt? The save backup remains available.'}elseif($Action -like 'stamina*'){'Change game data for Free Punches (Experimental)? The game must remain closed. Disable before installing or syncing roster files.'}elseif($Action -like '*Off'){'Restore the previous value if it has not changed since enabling the cheat?'}else{'Apply this cheat to '+$slot+'? A recovery copy will be saved first.'}
        if([System.Windows.Forms.MessageBox]::Show($form,$message,'Bruiser Enhanced - Cheats','YesNo','Question') -ne 'Yes'){return}
        $script:guiJobKey='cheat';$script:guiJobLabel='Cheat: '+$Action
        $script:guiActivityLabel.Text='Applying cheat. Keep Bruisers closed.'
        $argsToPass=@('-GameRoot',$script:guiRoot,'-Action',$Action)
        if($slot){$argsToPass+=@('-Slot',$slot)}
        $script:guiJob=Start-ModHiddenScript (Join-Path $PSScriptRoot 'Cheats.ps1') $argsToPass
        Set-ModDashboardBusy $true
    }catch{
        Write-ModLog ('Cheat request stopped: '+$_.Exception.Message) 'WARN'
        [void][System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Cheats','OK','Warning')
        if($null -eq $script:guiJob){Set-ModDashboardBusy $false}
    }
}
$script:guiCheatSlots.Add_SelectedIndexChanged({if(!$script:guiRefreshingCheats){Update-ModCheatReadout}})
$cheatRefresh.Add_Click({Refresh-ModCheatPanel})

Switch-ModDashboardPage 'Overview'

Trace-ModGuiStartup 'Creating game information and session activity'
$gameCard=New-Object System.Windows.Forms.Panel;$script:guiGameCard=$gameCard
$gameCard.BackColor=$script:ModGuiSurface;$gameCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $form $gameCard 738 93 422 216 $tlr
$gameHeader=New-ModGuiLabel 'Game Status' 13 -Bold;$gameHeader.AutoSize=$false
Place-ModWidget $gameCard $gameHeader 12 8 320 28 $tl
$script:guiStatusLabel=New-ModGuiLabel 'Checking game status...' 10 -Muted;$script:guiStatusLabel.AutoSize=$false
Place-ModWidget $gameCard $script:guiStatusLabel 12 40 395 28 $tlr
$script:guiPathLabel=New-ModGuiLabel 'Game folder' 9 -Muted;$script:guiPathLabel.AutoEllipsis=$true;$script:guiPathLabel.AutoSize=$false
Place-ModWidget $gameCard $script:guiPathLabel 12 72 395 22 $tlr
$browse=New-ModGuiButton 'Browse Game Folder';$browse.AutoSize=$false
Place-ModWidget $gameCard $browse 12 98 176 38 $tl
[void]$script:guiActionButtons.Add($browse)
$customLabel=New-ModGuiLabel 'Custom Boxers Location' 9 -Bold;$customLabel.AutoSize=$false
Place-ModWidget $gameCard $customLabel 12 154 165 23 $tl
$folder=New-ModGuiButton 'Open Folder';$folder.AutoSize=$false
Place-ModWidget $gameCard $folder 276 142 132 38 $tr
[void]$script:guiActionButtons.Add($folder)
$script:guiCustomPath=New-ModGuiLabel '' 9 -Muted;$script:guiCustomPath.AutoSize=$false;$script:guiCustomPath.AutoEllipsis=$true
Place-ModWidget $gameCard $script:guiCustomPath 12 184 395 22 $tlr
$script:guiToolTip=New-Object System.Windows.Forms.ToolTip
$script:guiToolTip.AutoPopDelay=15000
$script:guiToolTip.InitialDelay=400
$script:guiToolTip.SetToolTip($folder,'Open the CustomBoxers folder in File Explorer.')

$sessionCard=New-Object System.Windows.Forms.Panel;$script:guiSessionCard=$sessionCard
$sessionCard.BackColor=$script:ModGuiSurface;$sessionCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $form $sessionCard 738 321 422 361 $all
$heading=New-ModGuiLabel 'Session Activity' 13 -Bold;$heading.AutoSize=$false
Place-ModWidget $sessionCard $heading 12 8 280 29 $tl
$script:guiActivityLabel=New-ModGuiLabel 'Ready' 10 -Bold
$script:guiActivityLabel.ForeColor=$script:ModGuiAccent;$script:guiActivityLabel.AutoSize=$false
Place-ModWidget $sessionCard $script:guiActivityLabel 12 41 395 44 $tlr
$script:guiLogBox=New-ModGuiTextArea ''
$script:guiLogBox.Font=[System.Drawing.Font]::new('Segoe UI',9)
Place-ModWidget $sessionCard $script:guiLogBox 12 90 396 208 $all
$openLog=New-ModGuiButton 'Open Log';$openLog.AutoSize=$false
$copyLog=New-ModGuiButton 'Copy Activity';$copyLog.AutoSize=$false
Place-ModWidget $sessionCard $openLog 12 309 115 37 $bl
Place-ModWidget $sessionCard $copyLog 135 309 132 37 $bl

# Persistent action bar, visually separate from the settings content.
$footer=New-Object System.Windows.Forms.Panel;$footer.BackColor=$script:ModGuiSurface
Place-ModWidget $form $footer 0 695 1180 65 ($bl -bor [System.Windows.Forms.AnchorStyles]::Right)
$footerRule=New-Object System.Windows.Forms.Panel;$footerRule.BackColor=$script:ModGuiLine
Place-ModWidget $footer $footerRule 0 0 1180 1 $tlr
# Reserve a dedicated version/update column even at the minimum window width.
$script:guiVersionNote=New-ModGuiLabel "v$script:ModVersion" 9 -Bold
$script:guiVersionNote.AutoSize=$false;$script:guiVersionNote.AutoEllipsis=$true
Place-ModWidget $footer $script:guiVersionNote 460 5 168 23 $tl
$script:guiFooterUpdate=New-ModGuiButton 'Check for Updates'
$script:guiFooterUpdate.AutoSize=$false
$script:guiFooterUpdate.MinimumSize=[System.Drawing.Size]::new(112,28)
$script:guiFooterUpdate.Font=[System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
$script:guiFooterUpdate.AccessibleName='Check for launcher updates'
Place-ModWidget $footer $script:guiFooterUpdate 460 29 168 29 $tl
$script:guiToolTip.SetToolTip($script:guiFooterUpdate,'Check GitHub for a newer stable release. If available, confirm installation and restart.')
$script:guiFooterUpdate.Add_Click({
    if($script:guiUpdateVersion){Start-ModUpdateInstall}
    else{Start-ModUpdateCheck}
})
$script:guiFooterTitle=New-ModGuiLabel 'Ready' 12 -Bold;$script:guiFooterTitle.AutoSize=$false;$script:guiFooterTitle.AutoEllipsis=$true
Place-ModWidget $footer $script:guiFooterTitle 219 8 229 27 $tl
$script:guiFooterNote=New-ModGuiLabel 'Select an action above.' 9 -Muted;$script:guiFooterNote.AutoSize=$false;$script:guiFooterNote.AutoEllipsis=$true
Place-ModWidget $footer $script:guiFooterNote 219 36 229 21 $tl
$script:guiProgress=New-Object System.Windows.Forms.ProgressBar
$script:guiProgress.Style=[System.Windows.Forms.ProgressBarStyle]::Marquee
$script:guiProgress.MarqueeAnimationSpeed=30;$script:guiProgress.Visible=$false
Place-ModWidget $sessionCard $script:guiProgress 292 17 115 12 $tr
$redditButton=New-ModGuiButton 'Reddit: u/Tashawn';$redditButton.AutoSize=$false
$redditButton.Font=[System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
$redditButton.AccessibleName='Contact u/Tashawn on Reddit'
Place-ModWidget $footer $redditButton 887 13 139 39 $tr
$script:guiToolTip.SetToolTip($redditButton,'Reach out to Tae on Reddit: u/Tashawn')
$redditButton.Add_Click({
    try{Start-Process 'https://www.reddit.com/user/Tashawn/' -ErrorAction Stop}
    catch{[void][System.Windows.Forms.MessageBox]::Show($form,'Could not open the browser. Visit https://www.reddit.com/user/Tashawn/.','Contact on Reddit','OK','Information')}
})
# Original compact X glyph drawn into a small bitmap; no remote image dependency.
$xButton=New-ModGuiButton '@Tashawn';$xButton.AutoSize=$false
$xButton.AccessibleName='Contact @Tashawn on X'
$xIcon=[System.Drawing.Bitmap]::new(20,20)
$xGraphics=[System.Drawing.Graphics]::FromImage($xIcon)
$xPen=[System.Drawing.Pen]::new($script:ModGuiInk,1.5)
try{
    $xGraphics.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $xGraphics.DrawLine($xPen,17,2,3,18)
    $xPoints=[System.Drawing.Point[]]@(
        [System.Drawing.Point]::new(2,2),[System.Drawing.Point]::new(6,2),
        [System.Drawing.Point]::new(18,18),[System.Drawing.Point]::new(14,18)
    )
    $xGraphics.DrawPolygon($xPen,$xPoints)
}finally{$xPen.Dispose();$xGraphics.Dispose()}
$xButton.Image=$xIcon
$xButton.TextImageRelation=[System.Windows.Forms.TextImageRelation]::ImageBeforeText
$xButton.ImageAlign=[System.Drawing.ContentAlignment]::MiddleCenter
$xButton.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
Place-ModWidget $footer $xButton 735 13 147 39 $tr
$script:guiToolTip.SetToolTip($xButton,'Reach out to Tae on X: @Tashawn')
$xButton.Add_Click({
    try{Start-Process 'https://x.com/Tashawn' -ErrorAction Stop}
    catch{[void][System.Windows.Forms.MessageBox]::Show($form,'Could not open the browser. Visit https://x.com/Tashawn.','Contact on X','OK','Information')}
})
$close=New-ModGuiButton 'Exit';$close.AutoSize=$false;$close.MinimumSize=[System.Drawing.Size]::new(80,36)
Place-ModWidget $footer $close 1040 13 119 39 $tr
$play=New-ModGuiButton 'Play' -Primary
$play.Font=[System.Drawing.Font]::new('Segoe UI',17,[System.Drawing.FontStyle]::Bold)
$play.AutoSize=$false;$play.Tag=[pscustomobject]@{key='5';label='Start / Restart Bruisers'}
Place-ModWidget $footer $play 20 9 184 47 $tl
$play.Add_Click({param($sender,$e);Start-ModDashboardAction $sender.Tag.key $sender.Tag.label})
$script:guiPlay=$play;[void]$script:guiActionButtons.Add($play)
$form.ResumeLayout($true)
# Allocate more space to the existing inline editor while preserving the layout anchors.
$work=[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$width=[Math]::Max(1084,[Math]::Min(1320,$work.Width-38))
$height=[Math]::Max(650,[Math]::Min(860,$work.Height-58))
$form.ClientSize=[System.Drawing.Size]::new($width,$height)
Trace-ModGuiStartup 'Dashboard controls constructed'
function Close-ModUpdateWorker {
    $job=$script:guiUpdateJob
    $script:guiUpdateJob=$null
    if($null -eq $job){return}
    try{
        # Only this read-only child process can be stopped on exit/timeout.
        if(!$job.process.HasExited){$job.process.Kill();[void]$job.process.WaitForExit(500)}
    }catch{}finally{
        foreach($file in @($job.stdout,$job.stderr)){Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue}
        try{$job.process.Dispose()}catch{}
    }
}
function Set-ModUpdateFooter([string]$State,[string]$Message){
    $view=Get-ModUpdateFooterView $State
    $script:guiUpdateStatus.Text=$Message
    $script:guiVersionNote.Text="v$script:ModVersion"+$(if($view.caption){' | '+$view.caption}else{''})
    $script:guiVersionNote.ForeColor=switch($view.tone){
        'Success' {$script:ModGuiBlue}
        'Warning' {$script:ModGuiRed}
        default {$script:ModGuiInk}
    }
    $script:guiFooterUpdate.Text=$view.button
    $script:guiFooterUpdate.AccessibleName=$view.button
    $script:guiFooterUpdate.Enabled=$view.enabled
    $script:guiUpdateCheck.Enabled=$view.enabled
    $script:guiToolTip.SetToolTip($script:guiFooterUpdate,$Message)
    $script:guiToolTip.SetToolTip($script:guiVersionNote,$Message)
}
function Show-ModUpdateResult($Result){
    $script:guiUpdateReleaseUrl=''
    $script:guiUpdateOpen.Enabled=$false
    $script:guiUpdateInstall.Enabled=$false
    $script:guiUpdateVersion=''
    $state=[string]$Result.status
    if($state -eq 'Available'){
        if([string]$Result.releaseUrl -cmatch '^https://github\.com/[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_][A-Za-z0-9_.-]{0,99}/releases/tag/v[0-9]+\.[0-9]+\.[0-9]+$'){
            [void](ConvertTo-ModUpdateVersion ([string]$Result.version))
            $script:guiUpdateReleaseUrl=[string]$Result.releaseUrl
            $script:guiUpdateOpen.Enabled=$true
            $script:guiUpdateVersion=[string]$Result.version
            $script:guiUpdateInstall.Enabled=$true
        }else{
            Set-ModUpdateFooter 'Unavailable' 'The update release address could not be verified. Try again later.'
            return
        }
    }
    Set-ModUpdateFooter $state ([string]$Result.message)
}
function Start-ModUpdateCheck([switch]$Automatic){
    if($script:guiInstallingUpdate -or $null -ne $script:guiUpdateJob){return}
    try{
        $config=Get-ModUpdateConfiguration (Join-Path $PSScriptRoot 'update-config.json')
        if(!$config.repository){Show-ModUpdateResult (New-ModUpdateResult 'NotConfigured' 'GitHub repository is not configured in this build.');return}
        if($Automatic -and (!$config.autoCheck -or (Test-Path -LiteralPath $script:guiUpdateDisabledFlag -PathType Leaf))){
            Set-ModUpdateFooter 'Ready' 'Automatic check disabled. Select Check for Updates at any time.'
            return
        }
        $script:guiUpdateAutomatic=[bool]$Automatic
        $script:guiUpdateOpen.Enabled=$false;$script:guiUpdateInstall.Enabled=$false
        $script:guiUpdateReleaseUrl='';$script:guiUpdateVersion=''
        Set-ModUpdateFooter 'Checking' 'Checking stable GitHub releases...'
        $script:guiUpdateStarted=[DateTime]::UtcNow
        $script:guiUpdateJob=Start-ModHiddenScript (Join-Path $PSScriptRoot 'UpdateCheck.ps1')
    }catch{
        Close-ModUpdateWorker
        Show-ModUpdateResult (New-ModUpdateResult 'Unavailable' 'Update check could not start. The launcher still works offline.')
    }
}
function Sync-ModUpdateCheck {
    if($null -eq $script:guiUpdateJob){return}
    try{
        if($script:guiUpdateJob.process.HasExited){
            if($script:guiUpdateJob.process.ExitCode -ne 0){throw 'Update worker exited unexpectedly.'}
            $output=[IO.File]::ReadAllText($script:guiUpdateJob.stdout)
            $result=ConvertFrom-Json -InputObject $output
            if($result.status -notin @('Current','Available','NotConfigured','Incomplete','Unavailable') -or [string]::IsNullOrWhiteSpace([string]$result.message)){throw 'Invalid update result.'}
            Show-ModUpdateResult $result
        }elseif(([DateTime]::UtcNow-$script:guiUpdateStarted).TotalSeconds -ge 20){
            throw 'Update check timed out.'
        }else{return}
    }catch{
        Show-ModUpdateResult (New-ModUpdateResult 'Unavailable' 'GitHub update check was unavailable. Try again later.')
    }
    Close-ModUpdateWorker
    # An explicit check offers installation immediately. A startup check only
    # proceeds automatically if the player opted in, with failed attempts suppressed.
    if($script:guiUpdateVersion){
        $mode=Get-ModUpdateInstallIntent $script:guiUpdateAutomatic (Test-Path -LiteralPath $script:guiUpdateAutoFlag -PathType Leaf)
        if($mode -eq 'Manual'){Start-ModUpdateInstall}
        elseif($mode -eq 'Automatic'){Start-ModUpdateInstall -Automatic}
    }
}
function Set-ModUpdateDeferred([string]$State,[string]$Message,[bool]$Automatic){
    Set-ModUpdateFooter $State $Message
    if(!$Automatic){[void][System.Windows.Forms.MessageBox]::Show($form,$Message,'Launcher Updates','OK','Information')}
}
function Start-ModUpdateInstall([switch]$Automatic){
    if($script:guiInstallingUpdate -or !$script:guiUpdateVersion -or $null -ne $script:guiUpdateJob){return}
    $version=$script:guiUpdateVersion
    try{
        if($Automatic -and (Test-Path -LiteralPath $script:guiUpdateAttempt -PathType Leaf)){
            if(([IO.File]::ReadAllText($script:guiUpdateAttempt)).Trim() -ceq $version){
                Set-ModUpdateFooter 'Available' "v$version is available. Manually select Install Update to retry."
                return
            }
        }
        if($null -ne $script:guiJob -or $script:guiMountingEditor -or (Test-ModDashboardEditorDirty)){
            Set-ModUpdateDeferred 'Busy' 'Finish current launcher actions and save any boxer edits before installing.' ([bool]$Automatic);return
        }
        $game=[IO.Path]::GetFullPath((Join-Path $script:ModRoot '..\..'))
        if($game -ine $script:guiRoot){
            Set-ModUpdateDeferred 'WrongRoot' 'Return to the installation that contains this launcher before updating.' ([bool]$Automatic);return
        }
        if(@(Get-BruisersProcesses $game).Count -ne 0){
            Set-ModUpdateDeferred 'GameRunning' "v$version is available. Save and close Bruisers, then select Install Update in the bottom bar." ([bool]$Automatic);return
        }
        if(Test-Path -LiteralPath (Join-Path $script:ModRoot 'update-transaction.json')){throw 'Recover the interrupted update first.'}
        [void](ConvertTo-ModUpdateVersion $version)
        if(!$Automatic){
            $answer=[System.Windows.Forms.MessageBox]::Show($form,("Download and install v$version from the configured GitHub repository? The launcher will close, verify the download, back up its previous files and restart. The game must stay closed."),'Install Launcher Update','YesNo','Question')
            if($answer -ne [System.Windows.Forms.DialogResult]::Yes){return}
        }
        # Do not re-trigger the same automatic install on a failed restart.
        [IO.File]::WriteAllText($script:guiUpdateAttempt,$version)
        $work=Join-Path ([IO.Path]::GetTempPath()) ('TaeRosterUpdate-'+[Guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($work)
        foreach($name in @('UpdateInstaller.ps1','UpdateCore.ps1','UpdateInstallCore.ps1','MigrationCore.ps1','GameControl.ps1','WindowedStartup.ps1','ActionLock.ps1','GuiProcess.ps1')){
            $source=Join-Path $PSScriptRoot $name
            $target=Join-Path $work $name
            Copy-ModVerifiedFile $source $target (Get-ModFileSHA256 $source)
        }
        $parent=[Diagnostics.Process]::GetCurrentProcess()
        try{$startTicks=$parent.StartTime.ToUniversalTime().Ticks}finally{$parent.Dispose()}
        $params=@('-ModRoot',$script:ModRoot,'-Version',$version,'-ParentPid',([string]$PID),'-ParentStartTicks',([string]$startTicks))
        $script:guiInstallingUpdate=$true
        Set-ModUpdateFooter 'Installing' "Downloading and installing v$version. The launcher will restart."
        $script:guiUpdateInstall.Enabled=$false;$script:guiUpdateOpen.Enabled=$false
        $form.Refresh()
        try{
            Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList (Get-ModProcessArguments (Join-Path $work 'UpdateInstaller.ps1') $params) -WorkingDirectory $work -WindowStyle Hidden -ErrorAction Stop
        }catch{$script:guiInstallingUpdate=$false;throw}
        $form.Close()
    }catch{
        $script:guiInstallingUpdate=$false
        $script:guiUpdateInstall.Enabled=$true
        $script:guiUpdateOpen.Enabled=[bool]$script:guiUpdateReleaseUrl
        Set-ModUpdateFooter 'InstallFailed' 'Update could not start. No launcher files were replaced.'
        if(!$Automatic){[void][System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Launcher Updates','OK','Warning')}
        Write-ModLog ('Update could not start: '+$_.Exception.Message) 'WARN'
    }
}
function Sync-ModDashboardStatus {
    $script:guiPathLabel.Text=$script:guiRoot
    $profileDir=Join-Path $script:guiRoot 'mods\Taes Enhanced Roster\CustomBoxers'
    $script:guiCustomPath.Text=$profileDir
    $script:guiToolTip.SetToolTip($script:guiPathLabel,$script:guiRoot)
    $script:guiToolTip.SetToolTip($script:guiCustomPath,$profileDir)
    $oldGameState=$script:guiGameState
    $script:guiGameState='Unknown'
    $status='Select the Steam game folder containing data.win.'
    $footerTitle='Game folder required';$footerNote='Browse to the Bruisers Steam installation.';$playLabel='Play'
    if(Test-Path -LiteralPath (Join-Path $script:guiRoot 'data.win') -PathType Leaf){
        try{if(@(Get-BruisersProcesses $script:guiRoot).Count -gt 0){$script:guiGameState='Running';$status='Bruiser Is Running';$footerTitle='Bruiser Is Running';$playLabel='Restart'}else{$script:guiGameState='Closed';$status='Bruiser Is Closed';$footerTitle='Bruiser Is Closed'}}catch{$status='Game: status not verified';$footerTitle='Game status unverified'}
        $footerNote='Start or restart via Steam.'
        if(Test-Path -LiteralPath $profileDir -PathType Container){$count=@(Get-ChildItem -LiteralPath $profileDir -Filter '*.json' -File -ErrorAction SilentlyContinue).Count;$status+="   |   $count JSON file(s)"}
    }
    if($script:guiGameState -eq 'Closed'){$script:guiStatusLabel.ForeColor=$script:ModGuiBlue}
    elseif($script:guiGameState -eq 'Running'){$script:guiStatusLabel.ForeColor=$script:ModGuiInk}
    else{$script:guiStatusLabel.ForeColor=$script:ModGuiMuted}
    $script:guiStatusLabel.Text=$status
    if($oldGameState -ne $script:guiGameState -and $script:guiActivePage -eq 'Cheats' -and $null -eq $script:guiJob){Update-ModCheatReadout}
    $script:guiFooterTitle.Text=$footerTitle;$script:guiFooterNote.Text=$footerNote;$script:guiPlay.Text=$playLabel
}
function Sync-ModDashboardLog {
    if(!$script:ModLogPath -or !(Test-Path -LiteralPath $script:ModLogPath)){return}
    try{
        $length=(Get-Item -LiteralPath $script:ModLogPath).Length
        if($length -eq $script:guiLogLength){return}
        $lines=@(Get-Content -LiteralPath $script:ModLogPath -Encoding UTF8 -Tail 350 -ErrorAction Stop)
        $text=($lines | ForEach-Object {$_ -replace '^\d{4}-\d{2}-\d{2} (\d{2}:\d{2}:\d{2})\.\d{3} \[([^\]]+)\] \[PID \d+\] ','$1 [$2] '}) -join [Environment]::NewLine
        $script:guiLogBox.Text=$text
        $script:guiLogBox.SelectionStart=$script:guiLogBox.TextLength;$script:guiLogBox.ScrollToCaret()
        $script:guiLogLength=$length
    }catch{}
}
function Get-ModCustomFolderPath {
    return (Join-Path $script:guiRoot 'mods\Taes Enhanced Roster\CustomBoxers')
}
function Open-ModCustomFolder {
    $p=Get-ModCustomFolderPath
    try{
        if(!(Test-Path -LiteralPath $p -PathType Container)){throw 'CustomBoxers was not found. Extract the full ZIP into your game folder.'}
        Invoke-Item -LiteralPath $p -ErrorAction Stop
    }catch{[void][System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Open CustomBoxers','OK','Information')}
}
function Sync-ModCustomSelection {
    if($null -eq $script:guiCustomGrid -or $null -eq $script:guiEditSelected){return}
    $canEdit=($null -eq $script:guiJob  -and $script:guiCustomGrid.SelectedRows.Count -eq 1 -and $null -ne $script:guiCustomGrid.SelectedRows[0].Tag)
    $script:guiEditSelected.Enabled=$canEdit
    $script:guiDuplicateSelected.Enabled=$canEdit
}
function Refresh-ModCustomInventory {
    if($null -ne $script:guiJob -or $script:guiMountingEditor){return}
    $list=$script:guiCustomGrid
    $script:guiInventoryStatus.Text='Reading and validating folder profiles...'
    $script:guiInventoryStatus.ForeColor=$script:ModGuiMuted
    $script:guiInventoryStatus.Refresh()
    $list.SuspendLayout()
    try{
        $list.Rows.Clear();$script:guiCustomInventory=@()
        $path=Get-ModCustomFolderPath
        if(!(Test-Path -LiteralPath $path -PathType Container)){
            $script:guiInventoryStatus.Text='CustomBoxers not found. Extract the full release into the game folder.'
            return
        }
        $profiles=@(Get-CreatorInventory $path)
        foreach($entry in $profiles){
            $sum=0.0
            foreach($value in $entry.row.skill){$sum+=[double]$value}
            $index=$list.Rows.Add([object[]]@([string]$entry.row.nameID,('{0:0.##}' -f $sum),[string]$entry.file))
            $list.Rows[$index].Tag=$entry
        }
        $script:guiCustomInventory=$profiles
        $list.ClearSelection()
        $script:guiInventoryStatus.Text=('{0} folder profile(s) | Sync to load them into the game.' -f $profiles.Count)
        if($profiles.Count -eq 0){$script:guiInventoryStatus.Text='No profiles yet. Create a new boxer or add a compatible JSON file.'}
        $script:guiToolTip.SetToolTip($script:guiInventoryStatus,$script:guiInventoryStatus.Text)
    }catch{
        $list.Rows.Clear();$script:guiCustomInventory=@()
        $script:guiInventoryStatus.Text='Folder needs attention: '+$_.Exception.Message
        $script:guiInventoryStatus.ForeColor=[System.Drawing.Color]::FromArgb(244,99,103)
        $script:guiToolTip.SetToolTip($script:guiInventoryStatus,$script:guiInventoryStatus.Text)
        Write-ModLog ('Custom roster preview: '+$_.Exception.Message) 'WARN'
    }finally{$list.ResumeLayout();Sync-ModCustomSelection}
}
function Set-ModDashboardBusy([bool]$Busy){
    foreach($button in $script:guiActionButtons){$button.Enabled=!$Busy}
    $script:guiProgress.Visible=$Busy
    $script:guiCustomGrid.Enabled=!$Busy
    $script:guiCheatSlots.Enabled=!$Busy
    $script:guiInlineHost.Enabled=!$Busy
    $close.Enabled=!$Busy
    if(!$Busy){Sync-ModCustomSelection;Update-ModCheatReadout}
    if($Busy){$script:guiFooterTitle.Text='Action in progress';$script:guiFooterNote.Text='Follow the session activity and any open dialogs.'}
}
function Test-ModDashboardEditorDirty {
    if($null -eq $script:guiInlineModule){return $false}
    return [bool](& $script:guiInlineModule {Test-ModInlineCreatorDirty})
}
function Confirm-ModDashboardEditorDiscard {
    if($null -eq $script:guiInlineModule){return $true}
    return [bool](& $script:guiInlineModule {Confirm-ModInlineCreatorDiscard})
}
function Close-ModDashboardEditor {
    if($null -eq $script:guiInlineModule){return}
    $module=$script:guiInlineModule
    $script:guiInlineModule=$null
    try{& $module {Close-ModInlineCreator}}
    catch{Write-ModLog ('Inline creator cleanup: '+$_.Exception.Message) 'WARN'}
    finally{
        Remove-Module -ModuleInfo $module -Force -ErrorAction SilentlyContinue
        $script:guiInlineState=$null;$script:guiInlineRevision=0
        $script:guiInlinePlaceholder.Visible=$true
    }
}
function Ensure-ModInlineCreator {
    if($null -ne $script:guiInlineModule){return $true}
    if($script:guiMountingEditor -or $null -ne $script:guiJob){return $false}
    if(!(Test-Path -LiteralPath (Join-Path $script:guiRoot 'data.win') -PathType Leaf) -or !(Test-Path -LiteralPath (Get-ModCustomFolderPath) -PathType Container)){
        $script:guiInlinePlaceholder.Text='Select the Bruisers game folder containing the full mod installation.'
        return $false
    }
    $script:guiMountingEditor=$true
    try{
        $script:guiInlinePlaceholder.Text='Initializing the editor...'
        $script:guiInlinePlaceholder.Refresh()
        $script:guiInlineState=[pscustomobject]@{savedRevision=0;lastName='';lastFile=''}
        $script:guiInlineRevision=0
        $target=Join-Path $PSScriptRoot 'BoxerCreatorInline.psm1'
        foreach($file in @($target,(Join-Path $PSScriptRoot 'BoxerCreator.ps1'))){
            $tokens=$null;$parseErrors=$null
            [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$parseErrors)
            if(@($parseErrors).Count -gt 0){throw ('Creator syntax error: '+($parseErrors -join '; '))}
        }
        $modules=@(Import-Module -Name $target -ArgumentList @($script:guiRoot,$script:guiInlineHost,$form,$script:guiInlineState) -Force -Scope Local -PassThru -ErrorAction Stop | Where-Object {$_ -is [System.Management.Automation.PSModuleInfo] -and $_.Name -eq 'BoxerCreatorInline'})
        if($modules.Count -ne 1){throw 'The private editor module did not load.'}
        $script:guiInlineModule=$modules[0]
        $script:guiInlinePlaceholder.Visible=$false
        return $true
    }catch{
        foreach($control in @($script:guiInlineHost.Controls)){if($control -ne $script:guiInlinePlaceholder){$control.Dispose()}}
        $script:guiInlinePlaceholder.Text='Editor could not initialize. Select New Boxer to retry. '+$_.Exception.Message
        $script:guiInlinePlaceholder.Visible=$true
        Write-ModLog ('Inline creator error: '+$_.Exception.Message) 'WARN'
        return $false
    }finally{$script:guiMountingEditor=$false}
}
function Open-ModNativeCreator([ValidateSet('New','Edit','Duplicate')][string]$Mode='New'){
    if($null -ne $script:guiJob -or $script:guiMountingEditor){return}
    $initial=$null
    if($Mode -ne 'New'){
        if($script:guiCustomGrid.SelectedRows.Count -ne 1){return}
        $initial=$script:guiCustomGrid.SelectedRows[0].Tag
        if($null -eq $initial){return}
    }
    if(!(Ensure-ModInlineCreator)){
        if(!(Test-Path -LiteralPath (Join-Path $script:guiRoot 'data.win') -PathType Leaf)){
            Select-ModGameFolder
            if($Mode -ne 'New'){return}
        }
        if(!(Ensure-ModInlineCreator)){return}
    }
    try{
        $opened=& $script:guiInlineModule {param($mode,$entry) Open-ModInlineCreatorProfile $mode $entry} $Mode $initial
        if($opened){$script:guiActivityLabel.Text='Editing a fighter in Custom Roster.'}
    }catch{
        Write-ModLog ('Inline creator action: '+$_.Exception.Message) 'WARN'
        [void][System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Boxer Creator','OK','Warning')
    }
}
function Start-ModDashboardAction([string]$Key,[string]$Label){
    if($null -ne $script:guiJob -or $script:guiMountingEditor){return}
    if($Key -in @('1','2','3','4','7') -and (Get-ModStaminaPatchState (Join-Path $script:guiRoot 'data.win')) -in @('On','Mixed')){
        [void][System.Windows.Forms.MessageBox]::Show($form,'Disable Free Punches in Cheats before changing or hot-reloading the roster.','Cheat active','OK','Warning');return
    }
    if($Key -eq '9'){Open-ModNativeCreator 'New';return}
    if($Key -in @('1','2','3','4','7','10','11','12','14') -and (Test-ModDashboardEditorDirty)){
        [void][System.Windows.Forms.MessageBox]::Show($form,'Save and import your current boxer, or select New Boxer and discard unsaved edits before changing the roster.','Unsaved Boxer','OK','Information');return
    }
    if(!$script:ModLogPath){[void][System.Windows.Forms.MessageBox]::Show($form,'A session log could not be created. Use the Legacy CMD Launcher or check folder permissions.','Launcher','OK','Warning');return}
    try{
        $script:guiJobKey=$Key
        $script:guiJobLabel=$Label
        $script:guiActivityLabel.Text=$Label+' - working. Follow any action windows.'
        Write-ModLog ('GUI action: '+$Label)
        $argsToPass=@('-GuiAction',$Key,'-SelectedGameRoot',$script:guiRoot)
        $script:guiJob=Start-ModHiddenScript (Join-Path $PSScriptRoot 'Launcher.ps1') $argsToPass
        Set-ModDashboardBusy $true
        Sync-ModDashboardLog
    }catch{
        Write-ModWarning ('Could not start GUI action: '+$_.Exception.Message)
        $script:guiActivityLabel.Text='Action could not start. Review activity.'
        if($null -eq $script:guiJob){Set-ModDashboardBusy $false}
        Sync-ModDashboardLog
        [void][System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Launcher action could not start','OK','Warning')
    }
}
function Select-ModGameFolder {
    if($null -ne $script:guiJob){return}
    $dlg=New-Object System.Windows.Forms.OpenFileDialog;$dlg.Title='Select Bruisers data.win'
    $dlg.Filter='Bruisers game data (data.win)|data.win';$dlg.FileName='data.win';$dlg.CheckFileExists=$true
    try{
        if($dlg.ShowDialog($form) -eq 'OK' -and [IO.Path]::GetFileName($dlg.FileName) -ieq 'data.win'){
            $next=[IO.Path]::GetFullPath((Split-Path -Parent $dlg.FileName))
            try{Assert-ModFolderMigration $next}catch{[void][System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Mod folder migration required','OK','Warning');return}
            if($next -ine $script:guiRoot){
                if(!(Confirm-ModDashboardEditorDiscard)){return}
                Close-ModDashboardEditor
                $script:guiRoot=$next
            }
            Sync-ModDashboardStatus
            if($script:guiActivePage -eq 'Custom'){Refresh-ModCustomInventory;[void](Ensure-ModInlineCreator)}
            if($script:guiActivePage -eq 'Cheats'){Refresh-ModCheatPanel}
        }
    }finally{$dlg.Dispose()}
}
$browse.Add_Click({Select-ModGameFolder})
$cmd.Add_Click({
    if($null -ne $script:guiJob){return}
    if(!(Confirm-ModDashboardEditorDiscard)){return}
    Close-ModDashboardEditor
    try{Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList (Get-ModProcessArguments (Join-Path $PSScriptRoot 'Launcher.ps1')) -WindowStyle Normal -ErrorAction Stop;$form.Close()}
    catch{[void][System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Cannot Open Legacy CMD Launcher','OK','Warning')}
})
$folder.Add_Click({Open-ModCustomFolder})
$openLog.Add_Click({if($script:ModLogPath){Open-ModSessionLog}else{[void][System.Windows.Forms.MessageBox]::Show($form,'No log is available.','Session log','OK','Information')}})
$copyLog.Add_Click({if($script:guiLogBox.Text){[System.Windows.Forms.Clipboard]::SetText($script:guiLogBox.Text)}})
$close.Add_Click({$form.Close()})
$form.Add_FormClosing({
    param($sender,$e)
    if($null -ne $script:guiJob -or $script:guiMountingEditor){
        $e.Cancel=$true
        [void][System.Windows.Forms.MessageBox]::Show($form,'Finish or cancel the current action using its dialog before closing the launcher.','Action in progress','OK','Information')
        return
    }
    if(!(Confirm-ModDashboardEditorDiscard)){$e.Cancel=$true}
})
$timer=New-Object System.Windows.Forms.Timer;$timer.Interval=500
$timer.Add_Tick({
    try{
        if($script:guiMountingEditor -or $script:guiInstallingUpdate){return}
        Sync-ModDashboardLog
        Sync-ModUpdateCheck
        if($script:guiInstallingUpdate){return}
        if($null -ne $script:guiInlineState -and $script:guiInlineState.savedRevision -ne $script:guiInlineRevision){
            $script:guiInlineRevision=$script:guiInlineState.savedRevision
            $script:guiActivityLabel.Text='Saved '+[IO.Path]::GetFileName($script:guiInlineState.lastFile)+' to CustomBoxers.'
            Refresh-ModCustomInventory
            Sync-ModDashboardStatus
        }
        if($null -ne $script:guiJob){
            if($script:guiJob.process.HasExited){
                $code=-1
                try{
                    $code=Complete-ModHiddenScript $script:guiJob
                    Write-ModLog "GUI action process ended: $($script:guiJobLabel); exit $code."
                    if($code -ne 0){$script:guiActivityLabel.Text="Action stopped (exit $code). Review activity."}
                    else{$script:guiActivityLabel.Text='Action ended. Review activity for the result.'}
                }catch{Write-ModLog ('Could not read process result: '+$_.Exception.Message) 'WARN';$script:guiActivityLabel.Text='Verify outcome in session activity.'}
                finally{
                    $script:guiJob=$null;$script:guiJobKey=''
                    Set-ModDashboardBusy $false;Sync-ModDashboardLog;Sync-ModDashboardStatus
                    if($script:guiActivePage -eq 'Custom'){Refresh-ModCustomInventory;[void](Ensure-ModInlineCreator)}
            if($script:guiActivePage -eq 'Cheats'){Refresh-ModCheatPanel}
                }
            }
        }elseif(([DateTime]::UtcNow-$script:guiLastStatus).TotalSeconds -ge 4){
            $script:guiLastStatus=[DateTime]::UtcNow;Sync-ModDashboardStatus
        }
    }catch{Write-ModLog ('GUI timer error: '+$_.Exception.Message) 'WARN';$script:guiProgress.Visible=$false;$script:guiActivityLabel.Text='Check session activity for the current action.'}
})
function Move-RetiredModLaunchers {
    $manifestPath=Join-Path $PSScriptRoot 'retired-launchers.json'
    if(!(Test-Path -LiteralPath $manifestPath -PathType Leaf)){return}
    if(!(Test-Path -LiteralPath (Join-Path $script:ModRoot 'Enhanced Roster.bat') -PathType Leaf)){return}
    $manifest=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($manifestPath))
    $archive=Join-Path $script:ModRoot 'backups\legacy-setup'
    $moved=0
    foreach($entry in $manifest.PSObject.Properties){
        $name=[string]$entry.Name
        if([IO.Path]::GetFileName($name) -cne $name -or $name -ieq 'Enhanced Roster.bat'){continue}
        $path=Join-Path $script:ModRoot $name
        if(!(Test-Path -LiteralPath $path -PathType Leaf)){continue}
        try{
            $item=Get-Item -LiteralPath $path -Force
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){continue}
            $hash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant()
            if(@($entry.Value) -notcontains $hash){continue}
            [void](New-Item -ItemType Directory -Path $archive -Force)
            $dest=Join-Path $archive ($hash.Substring(0,12)+'-'+$name)
            if(Test-Path -LiteralPath $dest){$dest=Join-Path $archive ([Guid]::NewGuid().ToString('N')+'-'+$name)}
            [IO.File]::Move($path,$dest)
            $moved++
        }catch{Write-ModLog ("Old launcher left in place: "+$name+"; "+$_.Exception.Message) 'WARN'}
    }
    if($moved -gt 0){Write-ModLog ("Archived "+$moved+" recognized old setup files. Custom boxers and backups preserved.")}
}
$script:guiCustomGrid.Add_SelectionChanged({Sync-ModCustomSelection})
$script:guiCustomGrid.Add_CellDoubleClick({param($sender,$e);if($e.RowIndex -ge 0){Open-ModNativeCreator 'Edit'}})
$form.Add_Shown({
    Trace-ModGuiStartup 'Dashboard visible'
    try{Sync-ModDashboardStatus;Sync-ModDashboardLog;$timer.Start()}
    catch{Trace-ModGuiStartup ('Post-show status error: '+$_.Exception.Message)}
    if(Get-Command Hide-ModGuiConsole -ErrorAction SilentlyContinue){Hide-ModGuiConsole}
    Start-ModUpdateCheck -Automatic
    try{Move-RetiredModLaunchers;Sync-ModDashboardLog}catch{Trace-ModGuiStartup ('Legacy shortcut cleanup skipped: '+$_.Exception.Message)}
})
Trace-ModGuiStartup 'Opening dashboard window'
try{[void]$form.ShowDialog()}finally{$timer.Stop();$timer.Dispose();Close-ModUpdateWorker;Close-ModDashboardEditor;$xIcon.Dispose();if($null -ne $brandImage){$brandImage.Dispose()};$script:guiToolTip.Dispose();$form.Dispose();Trace-ModGuiStartup 'Dashboard closed'}
