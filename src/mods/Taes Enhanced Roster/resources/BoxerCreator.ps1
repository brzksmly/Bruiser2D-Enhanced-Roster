param([Parameter(Mandatory=$true)][string]$InstallRoot,[switch]$DirectGui,[string]$ReadyFile,
    [switch]$NativeDialog,[object]$Owner,[object]$NativeResult,
    [string]$InitialFile,[int]$InitialIndex=-1,[string]$InitialHash,[switch]$DuplicateProfile,
    [switch]$Inline,[object]$InlineHost,[object]$InlineState)
$ErrorActionPreference='Stop'
try{
if($DirectGui){Remove-Item Env:\TAE_ROSTER_GUI -ErrorAction SilentlyContinue}
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'FolderOwnership.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
. (Join-Path $PSScriptRoot 'GuiTheme.ps1')
Write-ModLog 'Boxer creator: initializing controls.'
$script:folder=Join-Path (Join-Path ([IO.Path]::GetFullPath($InstallRoot)) 'mods\Taes Enhanced Roster') 'CustomBoxers'
$script:backupDir=Join-Path (Split-Path -Parent $script:folder) 'backups\creator-profiles'
$script:protected=Get-FolderBaseNames
$script:inventory=@()
$script:editing=$null
$script:working=$null
$script:saved=$false
$script:dirty=$false
$script:populating=$false
$script:syncingSkill=$false
$script:fields=Get-CreatorFields
$script:guide=Get-CreatorGuide
$script:controls=@{}
$script:skills=@()
$script:sliders=@()
if(!(Test-Path -LiteralPath $script:folder -PathType Container)){throw 'CustomBoxers folder missing. Extract the full mod package into the selected game folder.'}

function New-CreatorColor([int]$R,[int]$G,[int]$B){[System.Drawing.Color]::FromArgb($R,$G,$B)}
$ink=$script:ModGuiInk
$paper=$script:ModGuiPaper
$accent=$script:ModGuiAccent
if($Inline){
    if($null -eq $InlineHost -or $null -eq $InlineState){throw 'Inline creator host is not available.'}
    $form=New-Object System.Windows.Forms.UserControl
    $form.Dock='Fill'
}else{
    $form=New-Object System.Windows.Forms.Form
    $form.Text='Tae''s Enhanced Bruiser2D | Boxer Creator'
    $form.StartPosition='CenterScreen'
    if($NativeDialog){$form.StartPosition='CenterParent';$form.ShowInTaskbar=$false}
    $form.ClientSize=[System.Drawing.Size]::new(1120,760)
    $form.MinimumSize=[System.Drawing.Size]::new(890,640)
}
$form.BackColor=$paper
$form.ForeColor=$ink
$form.Font=[System.Drawing.Font]::new('Segoe UI',10)
$form.AutoScaleMode='Dpi'
$script:form=$form
$script:creatorOwner=if($Inline){$Owner}else{$form}
$script:creatorInline=[bool]$Inline
$script:creatorInlineState=$InlineState
$script:tip=New-Object System.Windows.Forms.ToolTip
$script:tip.AutoPopDelay=15000
$script:tip.InitialDelay=300
$script:tip.ReshowDelay=100

function New-CreatorLabel([string]$Text){
    $label=New-Object System.Windows.Forms.Label
    $label.Text=$Text;$label.AutoSize=$true;$label.ForeColor=$script:ModGuiInk
    $label.Margin=[System.Windows.Forms.Padding]::new(5,9,6,5)
    return $label
}
function New-CreatorButton([string]$Text,[switch]$Primary){
    $button=New-Object System.Windows.Forms.Button
    $button.Text=$Text;$button.AutoSize=$true
    $button.MinimumSize=[System.Drawing.Size]::new(104,34)
    $button.Margin=[System.Windows.Forms.Padding]::new(5,4,5,4)
    Set-ModGuiButtonTheme $button ([bool]$Primary)
    return $button
}
function New-CreatorFlow {
    $panel=New-Object System.Windows.Forms.FlowLayoutPanel
    $panel.AutoSize=$true;$panel.AutoSizeMode='GrowAndShrink'
    $panel.WrapContents=$true;$panel.Dock='Fill'
    return $panel
}
function New-CreatorHelp([string]$Text){
    $label=New-CreatorLabel $Text
    $label.Font=[System.Drawing.Font]::new('Segoe UI',9)
    $label.ForeColor=$script:ModGuiMuted
    $label.MaximumSize=[System.Drawing.Size]::new(186,0)
    $label.Margin=[System.Windows.Forms.Padding]::new(5,1,5,6)
    return $label
}
function New-CreatorFieldLabel([string]$Title,[string]$Description){
    $box=New-Object System.Windows.Forms.TableLayoutPanel
    $box.ColumnCount=1;$box.RowCount=2;$box.AutoSize=$true;$box.AutoSizeMode='GrowAndShrink'
    $box.MaximumSize=[System.Drawing.Size]::new(200,0)
    $nameLabel=New-CreatorLabel $Title
    $nameLabel.Font=[System.Drawing.Font]::new('Segoe UI',10,[System.Drawing.FontStyle]::Bold)
    $box.Controls.Add($nameLabel,0,0)
    if($Description){$detail=New-CreatorHelp $Description;$box.Controls.Add($detail,0,1)}
    return $box
}
function New-CreatorChoice($Entries,[string]$Description){
    $combo=New-Object System.Windows.Forms.ComboBox
    $combo.DropDownStyle='DropDownList'
    Set-ModGuiInputTheme $combo
    $combo.Width=238;$combo.DropDownWidth=330;$combo.MaxDropDownItems=15
    $combo.Margin=[System.Windows.Forms.Padding]::new(4,7,4,5)
    $row=New-CreatorFlow
    $row.Controls.Add($combo)
    $swatch=$null
    if($Entries[0].PSObject.Properties.Name -contains 'rgb'){
        $swatch=New-Object System.Windows.Forms.Panel
        $swatch.Size=[System.Drawing.Size]::new(44,28)
        $swatch.Margin=[System.Windows.Forms.Padding]::new(6,6,4,3)
        $swatch.BorderStyle='FixedSingle'
        $row.Controls.Add($swatch)
    }
    $selectedDetail=$null
    $view=$row
    if($Entries[0].PSObject.Properties.Name -contains 'detail'){
        $selectedDetail=New-CreatorHelp ''
        $selectedDetail.MaximumSize=[System.Drawing.Size]::new(260,0)
        $selectedDetail.ForeColor=$accent
        $selectedDetail.Margin=[System.Windows.Forms.Padding]::new(5,0,5,6)
        $detailBox=New-Object System.Windows.Forms.TableLayoutPanel
        $detailBox.ColumnCount=1;$detailBox.RowCount=2
        $detailBox.AutoSize=$true;$detailBox.AutoSizeMode='GrowAndShrink'
        $detailBox.Dock='Top'
        [void]$detailBox.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize))
        [void]$detailBox.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize))
        $detailBox.Controls.Add($row,0,0);$detailBox.Controls.Add($selectedDetail,0,1)
        $view=$detailBox
    }
    $combo.Tag=[pscustomobject]@{entries=@($Entries);swatch=$swatch;description=$Description;detailLabel=$selectedDetail}
    if($null -ne $swatch){
        $combo.DrawMode=[System.Windows.Forms.DrawMode]::OwnerDrawFixed
        $combo.ItemHeight=24
        $combo.Add_DrawItem({
            param($sender,$eventArgs)
            $eventArgs.DrawBackground()
            if($eventArgs.Index -lt 0 -or $eventArgs.Index -ge $sender.Items.Count){return}
            $entry=$sender.Tag.entries[$eventArgs.Index]
            $color=[System.Drawing.ColorTranslator]::FromHtml([string]$entry.rgb)
            $brush=[System.Drawing.SolidBrush]::new($color)
            $pen=[System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(100,100,100))
            try{
                $bounds=$eventArgs.Bounds
                $rect=[System.Drawing.Rectangle]::new(($bounds.X+4),($bounds.Y+4),22,([math]::Max(1,$bounds.Height-8)))
                $eventArgs.Graphics.FillRectangle($brush,$rect)
                $eventArgs.Graphics.DrawRectangle($pen,$rect)
                $textRect=[System.Drawing.Rectangle]::new(($bounds.X+32),$bounds.Y,([math]::Max(1,$bounds.Width-34)),$bounds.Height)
                $flags=[System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis
                [System.Windows.Forms.TextRenderer]::DrawText($eventArgs.Graphics,[string]$sender.Items[$eventArgs.Index],$eventArgs.Font,$textRect,$eventArgs.ForeColor,$flags)
            }finally{$brush.Dispose();$pen.Dispose()}
            $eventArgs.DrawFocusRectangle()
        })
    }
    foreach($entry in $Entries){
        [void]$combo.Items.Add(('{0} - {1}' -f $entry.id,$entry.label))
    }
    $combo.Add_SelectedIndexChanged({
        param($sender,$eventArgs)
        if($sender.SelectedIndex -ge 0){
            $meta=$sender.Tag;$entry=$meta.entries[$sender.SelectedIndex]
            if($null -ne $meta.swatch){
                $meta.swatch.BackColor=[System.Drawing.ColorTranslator]::FromHtml([string]$entry.rgb)
                $script:tip.SetToolTip($meta.swatch,('{0} | {1}' -f $entry.label,$entry.rgb))
            }
            if($null -ne $meta.detailLabel){
                $meta.detailLabel.Text=[string]$entry.detail
                $script:tip.SetToolTip($sender,[string]$entry.detail)
            }
        }
        if(!$script:populating){$script:dirty=$true}
    })
    $script:tip.SetToolTip($combo,$Description)
    $combo.SelectedIndex=0
    return [pscustomobject]@{control=$combo;view=$view}
}
function Set-CreatorFieldValue($Control,$Value){
    if($Control -is [System.Windows.Forms.ComboBox]){
        $entries=$Control.Tag.entries
        $index=-1
        for($i=0;$i -lt $entries.Count;$i++){if([double]$entries[$i].id -eq [double]$Value){$index=$i;break}}
        if($index -lt 0){throw "Existing profile uses an unsupported preset ID: $Value"}
        $Control.SelectedIndex=$index
    }else{$Control.Value=[decimal]$Value}
}
function Get-CreatorFieldValue($Control){
    if($Control -is [System.Windows.Forms.ComboBox]){
        if($Control.SelectedIndex -lt 0){throw 'Select a preset before saving.'}
        return [double]$Control.Tag.entries[$Control.SelectedIndex].id
    }
    return [double]$Control.Value
}
function Update-CreatorHeight($Control){
    # Native CharEditHeightText interpolates 68..79 inches over -0.10..0.20.
    $inches=[int][math]::Round(68.0+11.0*(([double]$Control.Value+0.1)/0.3),[System.MidpointRounding]::AwayFromZero)
    $feet=[int][math]::Floor($inches/12)
    $Control.Tag.Text=('{0} ft {1} in (game display)' -f $feet,($inches%12))
}
function New-CreatorGrid([int]$Cols){
    $grid=New-Object System.Windows.Forms.TableLayoutPanel
    $grid.ColumnCount=$Cols;$grid.RowCount=0;$grid.AutoSize=$true;$grid.AutoSizeMode='GrowAndShrink'
    $grid.Dock='Top';$grid.Padding=[System.Windows.Forms.Padding]::new(12)
    return $grid
}
function Add-CreatorGridRow($Grid,$Left,$Right){
    $i=$Grid.RowCount;$Grid.RowCount=$i+1
    [void]$Grid.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
    $Grid.Controls.Add($Left,0,$i)
    $Grid.Controls.Add($Right,1,$i)
}
function New-CreatorNumber([decimal]$Min,[decimal]$Max,[int]$Decimals){
    $control=New-Object System.Windows.Forms.NumericUpDown
    Set-ModGuiInputTheme $control
    $control.Minimum=$Min;$control.Maximum=$Max;$control.DecimalPlaces=$Decimals
    if($Decimals -eq 3){$control.Increment=[decimal]0.005}
    elseif($Decimals -eq 2){$control.Increment=[decimal]0.25}
    else{$control.Increment=1}
    $control.Width=125;$control.Margin=[System.Windows.Forms.Padding]::new(4,5,4,5)
    $control.Add_ValueChanged({if(!$script:populating){$script:dirty=$true}})
    return $control
}
function Show-CreatorError([string]$Text){
    Write-ModWarning ('Creator: '+$Text)
    if($Inline){if($null -ne $InlineState -and $InlineState.PSObject.Properties['notice']){& $InlineState.notice $Text 'Boxer Creator'};return}
    [void][System.Windows.Forms.MessageBox]::Show($script:creatorOwner,$Text,'Boxer Creator',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Warning)
}
function Confirm-CreatorDiscard {
    if(!$script:dirty){return $true}
    if($Inline){
        if($null -eq $InlineState -or !$InlineState.PSObject.Properties['ask']){return $false}
        return [bool](& $InlineState.ask 'Discard unsaved changes?' 'Boxer Creator')
    }
    return ([System.Windows.Forms.MessageBox]::Show($script:creatorOwner,'Discard unsaved changes?','Boxer Creator',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question) -eq [System.Windows.Forms.DialogResult]::Yes)
}
function Refresh-CreatorList {
    $script:inventory=@(Get-CreatorInventory $script:folder)
    if($null -ne $script:list){
        $script:list.Items.Clear()
        foreach($item in $script:inventory){[void]$script:list.Items.Add(('{0}  |  {1}' -f $item.row.nameID,$item.file))}
        $script:count.Text=('{0} profile(s) in folder' -f $script:inventory.Count)
    }
}
function Open-CreatorProfile($Row,$EditEntry){
    $script:populating=$true
    try{
        $script:working=Copy-CreatorRow $Row
        $script:editing=$EditEntry
        $script:name.Text=[string]$Row.nameID
        $script:name.ReadOnly=($null -ne $EditEntry)
        for($i=0;$i -lt 6;$i++){$script:skills[$i].Value=[decimal]$Row.skill[$i]}
        foreach($key in $script:fields.Keys){Set-CreatorFieldValue $script:controls[$key] $Row.$key}
        $script:early.Checked=[bool]$Row.earlyKO
        if($null -eq $EditEntry){$script:mode.Text='New fighter / duplicate - unique name required'}
        else{$script:mode.Text='Editing: '+[string]$EditEntry.file+' (name locked)'}
        $script:status.Text='Ready. Save writes a validated JSON file directly into CustomBoxers.'
        $script:dirty=$false
    }finally{$script:populating=$false}
}
function Set-CreatorSkillTotal {
    if($script:skills.Count -ne 6 -or $null -eq $script:total){return}
    $sum=0.0
    foreach($num in $script:skills){$sum+=[double]$num.Value}
    $script:total.Text=('Skill total: {0:0.##} / 150' -f $sum)
}
function Open-CreatorEntry($Entry,[switch]$Duplicate){
    if($Duplicate){
        $row=Get-CreatorTemplate;$src=Copy-CreatorRow $Entry.row
        foreach($key in @(Get-CreatorEditableKeys)){$row.$key=$src.$key}
        $candidate=[string]$src.nameID
        if($candidate.Length -gt 74){$candidate=$candidate.Substring(0,74)}
        $row.nameID=$candidate+' Copy'
        Open-CreatorProfile $row $null
        $script:dirty=$true
    }else{Open-CreatorProfile $Entry.row $Entry}
    Set-CreatorSkillTotal
}
function Open-CreatorSelected([switch]$Duplicate){
    if($script:list.SelectedIndex -lt 0){Show-CreatorError 'Select a fighter from the folder list first.';return}
    if(!(Confirm-CreatorDiscard)){return}
    Open-CreatorEntry $script:inventory[$script:list.SelectedIndex] -Duplicate:$Duplicate
}
# These exported functions run in the persistent private module scope, including
# all control event handlers and the original file validation/save implementation.
function Test-ModInlineCreatorDirty {return [bool]$script:dirty}
function Confirm-ModInlineCreatorDiscard {return (Confirm-CreatorDiscard)}
function Open-ModInlineCreatorProfile([ValidateSet('New','Edit','Duplicate')][string]$Mode,$Entry){
    try{
        if(!(Confirm-CreatorDiscard)){return $false}
        if($Mode -eq 'New'){
            Open-CreatorProfile (Get-CreatorTemplate) $null;Set-CreatorSkillTotal;return $true
        }
        if($null -eq $Entry){throw 'Select a fighter from the roster table.'}
        # Re-read the source with its exact path, index and SHA-256 before opening it.
        Refresh-CreatorList
        $match=@($script:inventory | Where-Object {$_.path -ieq $Entry.path -and $_.index -eq $Entry.index -and $_.hash -ceq $Entry.hash})
        if($match.Count -ne 1){throw 'The selected profile changed. Refresh the roster table and select the fighter again.'}
        Open-CreatorEntry $match[0] -Duplicate:($Mode -eq 'Duplicate')
        return $true
    }catch{Show-CreatorError $_.Exception.Message;return $false}
}
function Close-ModInlineCreator {
    if($null -ne $script:tip){$script:tip.Dispose()}
    if($null -ne $script:form){$script:form.Dispose()}
}

$layout=New-Object System.Windows.Forms.TableLayoutPanel
$layout.Dock='Fill';$layout.ColumnCount=2;$layout.RowCount=3
$layout.Padding=[System.Windows.Forms.Padding]::new(14)
if($Inline){$layout.ColumnCount=1;$layout.Padding=[System.Windows.Forms.Padding]::new(6)}
else{[void]$layout.ColumnStyles.Add(([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute,300)))}
[void]$layout.ColumnStyles.Add(([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent,100)))
[void]$layout.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
[void]$layout.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent,100)))
[void]$layout.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
$form.Controls.Add($layout)
$header=New-Object System.Windows.Forms.TableLayoutPanel
$header.Dock='Fill';$header.AutoSize=$true;$header.RowCount=2;$header.ColumnCount=1
$head=New-CreatorLabel 'Boxer Creator'
$head.Font=[System.Drawing.Font]::new('Segoe UI',23,[System.Drawing.FontStyle]::Bold)
if($Inline){$head.Font=[System.Drawing.Font]::new('Segoe UI',15,[System.Drawing.FontStyle]::Bold);$head.Margin=[System.Windows.Forms.Padding]::new(5,2,5,1)}
$head.ForeColor=$accent
$sub=New-CreatorLabel 'Skills, appearance and gear. Save directly to CustomBoxers.'
$sub.ForeColor=$script:ModGuiMuted
$header.Controls.Add($head,0,0)
if(!$Inline){$header.Controls.Add($sub,0,1)}else{$header.RowCount=1;$sub.Dispose()}
$layout.Controls.Add($header,0,0);if(!$Inline){$layout.SetColumnSpan($header,2)}

$script:list=$null;$script:count=$null
if(!$Inline){
$left=New-Object System.Windows.Forms.TableLayoutPanel
$left.Dock='Fill';$left.RowCount=4;$left.ColumnCount=1
$left.BackColor=$script:ModGuiSurface
[void]$left.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
[void]$left.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
[void]$left.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent,100)))
[void]$left.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
$left.Margin=[System.Windows.Forms.Padding]::new(0,4,12,4)
$folderLabel=New-CreatorLabel 'Fighter Profiles'
$folderLabel.ForeColor=$accent
$folderLabel.Font=[System.Drawing.Font]::new('Segoe UI',12,[System.Drawing.FontStyle]::Bold)
$left.Controls.Add($folderLabel,0,0)
$script:count=New-CreatorLabel ''
$script:count.ForeColor=$script:ModGuiMuted
$left.Controls.Add($script:count,0,1)
$script:list=New-Object System.Windows.Forms.ListBox
$script:list.Dock='Fill';$script:list.HorizontalScrollbar=$true
Set-ModGuiInputTheme $script:list
$left.Controls.Add($script:list,0,2)
$leftButtons=New-CreatorFlow
$leftButtons.MaximumSize=[System.Drawing.Size]::new(280,0)
$newBtn=New-CreatorButton 'New boxer' -Primary
$editBtn=New-CreatorButton 'Edit selected'
$dupBtn=New-CreatorButton 'Duplicate'
$refreshBtn=New-CreatorButton 'Refresh list'
$folderBtn=New-CreatorButton 'Open folder'
foreach($button in @($newBtn,$editBtn,$dupBtn,$refreshBtn,$folderBtn)){$leftButtons.Controls.Add($button)}
$left.Controls.Add($leftButtons,0,3);$layout.Controls.Add($left,0,1)
}

$right=New-Object System.Windows.Forms.TableLayoutPanel
$right.Dock='Fill';$right.RowCount=3;$right.ColumnCount=1
[void]$right.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
[void]$right.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize)))
[void]$right.RowStyles.Add(([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Percent,100)))
$script:mode=New-CreatorLabel ''
$script:mode.ForeColor=$script:ModGuiMuted;$right.Controls.Add($script:mode,0,0)
$identity=New-CreatorGrid 2
[void]$identity.ColumnStyles.Add(([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute,144)))
[void]$identity.ColumnStyles.Add(([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent,100)))
$script:name=New-Object System.Windows.Forms.TextBox
Set-ModGuiInputTheme $script:name
$script:name.MaxLength=80;$script:name.Dock='Fill';$script:name.Margin=[System.Windows.Forms.Padding]::new(4,5,4,5)
$script:name.Add_TextChanged({if(!$script:populating){$script:dirty=$true}})
Add-CreatorGridRow $identity (New-CreatorLabel 'Fighter name') $script:name
$right.Controls.Add($identity,0,1)
$tabs=New-Object System.Windows.Forms.TabControl
$tabs.Dock='Fill';Set-ModGuiTabs $tabs 130;$right.Controls.Add($tabs,0,2)
if($Inline){$layout.Controls.Add($right,0,1)}else{$layout.Controls.Add($right,1,1)}
$grids=@{}
foreach($section in @('Skills','Appearance','Gear','Personality')){
    $page=New-Object System.Windows.Forms.TabPage
    $page.Text=$section;$page.AutoScroll=$true;$page.BackColor=$script:ModGuiPaper;$page.UseVisualStyleBackColor=$false;$page.ForeColor=$script:ModGuiInk
    $grid=New-CreatorGrid 2
    [void]$grid.ColumnStyles.Add(([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute,210)))
    [void]$grid.ColumnStyles.Add(([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent,100)))
    $page.Controls.Add($grid);[void]$tabs.TabPages.Add($page);$grids[$section]=$grid
}
$skillGuide=New-CreatorLabel 'Six native skill ratings (0-25). Higher ratings generally improve the corresponding ability.'
$skillGuide.MaximumSize=[System.Drawing.Size]::new(520,0)
$grid=$grids['Skills'];$grid.RowCount=1
[void]$grid.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::AutoSize))
$grid.Controls.Add($skillGuide,0,0);$grid.SetColumnSpan($skillGuide,2)
for($i=0;$i -lt 6;$i++){
    $num=New-CreatorNumber 0 25 2
    $slide=New-Object System.Windows.Forms.TrackBar
    $slide.BackColor=$script:ModGuiPaper;$slide.Minimum=0;$slide.Maximum=250;$slide.TickFrequency=50
    $slide.SmallChange=5;$slide.LargeChange=10
    $slide.AutoSize=$false;$slide.Size=[System.Drawing.Size]::new(185,36)
    $slide.Tag=$num;$num.Tag=$slide
    $slide.Add_ValueChanged({
        param($sender,$eventArgs)
        if(!$script:syncingSkill){
            $script:syncingSkill=$true
            try{$sender.Tag.Value=[decimal]($sender.Value/10.0)}finally{$script:syncingSkill=$false}
        }
    })
    $num.Add_ValueChanged({
        param($sender,$eventArgs)
        if(!$script:syncingSkill){
            $script:syncingSkill=$true
            try{$sender.Tag.Value=[int][math]::Round([double]$sender.Value*10)}finally{$script:syncingSkill=$false}
        }
        Set-CreatorSkillTotal
    })
    $line=New-CreatorFlow
    $line.Controls.Add($slide);$line.Controls.Add($num)
    $skillInfo=$script:guide.skills[$i]
    $script:tip.SetToolTip($num,[string]$skillInfo.description)
    $script:tip.SetToolTip($slide,[string]$skillInfo.description)
    Add-CreatorGridRow $grid (New-CreatorFieldLabel $skillInfo.name $skillInfo.description) $line
    $script:skills+=$num;$script:sliders+=$slide
}
$script:total=New-CreatorLabel 'Skill total: 0 / 150'
$script:total.ForeColor=$accent
Add-CreatorGridRow $grid (New-CreatorLabel 'Combined rating') $script:total
foreach($key in $script:fields.Keys){
    $spec=$script:fields[$key]
    $description=[string]$script:guide.help.$key
    $label=New-CreatorFieldLabel $spec[0] $description
    if($script:guide.choices.PSObject.Properties.Name -contains $key){
        $choice=New-CreatorChoice @($script:guide.choices.$key) $description
        $script:controls[$key]=$choice.control
        Add-CreatorGridRow $grids[$spec[4]] $label $choice.view
    }else{
        $num=New-CreatorNumber $spec[1] $spec[2] $spec[3]
        $script:controls[$key]=$num
        $script:tip.SetToolTip($num,$description)
        if($key -eq 'height'){
            $heightText=New-CreatorLabel ''
            $heightText.ForeColor=$accent
            $num.Tag=$heightText
            $num.Add_ValueChanged({param($sender,$eventArgs);Update-CreatorHeight $sender})
            Update-CreatorHeight $num
            $line=New-CreatorFlow;$line.Controls.Add($num);$line.Controls.Add($heightText)
            Add-CreatorGridRow $grids[$spec[4]] $label $line
        }else{Add-CreatorGridRow $grids[$spec[4]] $label $num}
    }
}
$script:early=New-Object System.Windows.Forms.CheckBox
$script:early.Text='Enabled';$script:early.AutoSize=$true
$script:early.Add_CheckedChanged({if(!$script:populating){$script:dirty=$true}})
Add-CreatorGridRow $grids['Skills'] (New-CreatorFieldLabel 'Early KO flag' $script:guide.help.earlyKO) $script:early
foreach($section in @('Appearance','Gear')){
    $note=New-CreatorLabel 'Color swatches use native tint values. Sprite lighting may alter the actual hue. Hair and face descriptions reflect visible differences in the native presets; they are descriptive, not official preset names.'
    $note.MaximumSize=[System.Drawing.Size]::new(420,0)
    $grid=$grids[$section];$i=$grid.RowCount;$grid.RowCount=$i+1
    $grid.Controls.Add($note,0,$i);$grid.SetColumnSpan($note,2)
}

$footer=New-Object System.Windows.Forms.TableLayoutPanel
$footer.Dock='Fill';$footer.AutoSize=$true;$footer.RowCount=3;$footer.ColumnCount=1
$footer.BackColor=$script:ModGuiSurface
$destination=New-CreatorLabel ('Automatic import: '+$script:folder)
if($Inline){$destination.Text='Save writes directly to CustomBoxers. Load the folder to apply it in game.';$destination.Margin=[System.Windows.Forms.Padding]::new(5,3,5,2);$destination.Font=[System.Drawing.Font]::new('Segoe UI',9)}
$destination.MaximumSize=[System.Drawing.Size]::new($(if($Inline){590}else{900}),0);$footer.Controls.Add($destination,0,0)
$script:status=New-CreatorLabel 'Ready.'
$script:status.ForeColor=$accent;$script:status.MaximumSize=[System.Drawing.Size]::new($(if($Inline){590}else{900}),0)
if($Inline){$script:status.Margin=[System.Windows.Forms.Padding]::new(5,2,5,2);$script:status.Font=[System.Drawing.Font]::new('Segoe UI',9)}
$footer.Controls.Add($script:status,0,1)
$actions=New-CreatorFlow
$saveBtn=New-CreatorButton 'Save && Import' -Primary
$actions.Controls.Add($saveBtn)
if(!$Inline){$closeBtn=New-CreatorButton 'Close / return to launcher';$actions.Controls.Add($closeBtn)}
$footer.Controls.Add($actions,0,2)
$layout.Controls.Add($footer,0,2);if(!$Inline){$layout.SetColumnSpan($footer,2)}

if(!$Inline){
$newBtn.Add_Click({
    if(Confirm-CreatorDiscard){Open-CreatorProfile (Get-CreatorTemplate) $null;Set-CreatorSkillTotal}
})
$editBtn.Add_Click({try{Open-CreatorSelected}catch{Show-CreatorError $_.Exception.Message}})
$dupBtn.Add_Click({try{Open-CreatorSelected -Duplicate}catch{Show-CreatorError $_.Exception.Message}})
$script:list.Add_DoubleClick({try{Open-CreatorSelected}catch{Show-CreatorError $_.Exception.Message}})
$refreshBtn.Add_Click({try{Refresh-CreatorList}catch{Show-CreatorError $_.Exception.Message}})
$folderBtn.Add_Click({try{Invoke-Item -LiteralPath $script:folder}catch{Show-CreatorError $_.Exception.Message}})
}
$saveBtn.Add_Click({
    try{
        # Validate typed text before copying values from the numeric controls.
        if(!$script:form.ValidateChildren()){throw 'Correct the invalid input before saving.'}
        $row=Copy-CreatorRow $script:working
        $row.nameID=$script:name.Text.Trim()
        if($row.nameID -eq 'New Boxer'){throw 'Give the fighter a unique name before saving.'}
        $values=@();foreach($num in $script:skills){$values+=[double]$num.Value};$row.skill=$values
        foreach($key in $script:fields.Keys){$row.$key=Get-CreatorFieldValue $script:controls[$key]}
        $row.earlyKO=[bool]$script:early.Checked
        $result=Save-CreatorProfile $script:folder $script:backupDir $row $script:editing $script:protected
        $script:saved=$true;$script:dirty=$false
        if($script:creatorInline){
            $script:creatorInlineState.lastFile=[string]$result.path
            $script:creatorInlineState.lastName=[string]$result.name
            $script:creatorInlineState.savedRevision=[int]$script:creatorInlineState.savedRevision+1
        }
        Write-ModLog ('Creator imported: '+$result.name+' | '+[IO.Path]::GetFileName($result.path)) 'OK'
        Refresh-CreatorList
        $matches=@($script:inventory | Where-Object {$_.path -ieq $result.path -and $_.row.nameID -ceq $result.name})
        if($matches.Count -eq 1){Open-CreatorProfile $matches[0].row $matches[0]}
        $script:status.Text='Saved: '+[IO.Path]::GetFileName($result.path)+'. Load the folder to apply it in game.'
        Set-CreatorSkillTotal
    }catch{Show-CreatorError $_.Exception.Message}
})
if($Inline){
    Open-CreatorProfile (Get-CreatorTemplate) $null
    Set-CreatorSkillTotal
    $InlineHost.Controls.Add($form)
    $form.BringToFront()
    Write-ModLog 'Boxer creator mounted in Create Boxer tab.'
}else{
$closeBtn.Add_Click({$script:form.Close()})
$form.Add_FormClosing({param($sender,$eventArgs);if(!(Confirm-CreatorDiscard)){$eventArgs.Cancel=$true}})
$script:creatorRefreshStarted=$false
$form.Add_Shown({
    param($sender,$eventArgs)
    Show-ModGuiForeground $sender
    Write-ModLog 'Boxer creator window shown.'
    if($DirectGui){
        if($ReadyFile){
            try{
                $temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
                $path=[IO.Path]::GetFullPath($ReadyFile)
                if(([IO.Path]::GetDirectoryName($path) -ieq $temp) -and ([IO.Path]::GetFileName($path) -match '^TaeRosterCreator-[a-f0-9]{32}\.ready$')){
                    [IO.File]::WriteAllText($path,[string]$PID)
                }
            }catch{Write-ModWarning ('Creator readiness notification failed: '+$_.Exception.Message)}
        }
        Hide-ModOwnedConsole
    }
    if(!$script:creatorRefreshStarted){
        $script:creatorRefreshStarted=$true
        $script:status.Text='Reading CustomBoxers folder...'
        $script:form.Refresh()
        [void]$sender.BeginInvoke([System.Action]{
            if($script:form.IsDisposed -or $script:form.Disposing){return}
            try{
                Write-ModLog 'Creator reading CustomBoxers folder.'
                Refresh-CreatorList
                $script:status.Text='Ready. Save imports directly into CustomBoxers.'
                if($NativeDialog -and $InitialFile){
                    # Re-read and compare the selected immutable file/index/hash, never trust a stale dashboard row.
                    $selectedIndex=-1
                    for($i=0;$i -lt $script:inventory.Count;$i++){
                        $entry=$script:inventory[$i]
                        if($entry.path -ieq $InitialFile -and $entry.index -eq $InitialIndex -and $entry.hash -ceq $InitialHash){$selectedIndex=$i;break}
                    }
                    if($selectedIndex -ge 0){
                        $script:list.SelectedIndex=$selectedIndex
                        Open-CreatorSelected -Duplicate:$DuplicateProfile
                    }else{Show-CreatorError 'The selected profile changed since the dashboard was refreshed. Refresh the Create Boxer tab and select it again.';$script:form.Close();return}
                }
                Write-ModLog 'Creator folder inventory ready.'
            }catch{Show-CreatorError $_.Exception.Message;$script:status.Text='Folder needs attention. Refresh after correcting the reported file.'}
        })
    }
})
try{
    Open-CreatorProfile (Get-CreatorTemplate) $null
    Set-CreatorSkillTotal
    Write-ModLog 'Creator controls ready; opening window.'
    if($NativeDialog){[void]$form.ShowDialog($Owner)}else{[void]$form.ShowDialog()}
}finally{$script:tip.Dispose();$form.Dispose()}
if($NativeDialog){
    if($null -ne $NativeResult){$NativeResult.code=if($script:saved){0}else{2}}
    return
}
if($script:saved){exit 0}
exit 2
}
}catch{
    $detail=$_.Exception.Message
    if($Inline){
        if($null -ne $script:tip){$script:tip.Dispose()}
        if($null -ne $script:form){$script:form.Dispose()}
        throw
    }
    if(Get-Command Write-ModLog -ErrorAction SilentlyContinue){Write-ModLog ('Creator startup error: '+$detail) 'ERROR'}
    try{
        Add-Type -AssemblyName System.Windows.Forms
        if($NativeDialog -and $null -ne $Owner){[void][System.Windows.Forms.MessageBox]::Show($Owner,$detail,'Boxer Creator could not open',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error)}
        else{[void][System.Windows.Forms.MessageBox]::Show($detail,'Boxer Creator could not open',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error)}
    }catch{}
    Microsoft.PowerShell.Utility\Write-Host ('Creator error: '+$detail) -ForegroundColor Red
    if($NativeDialog){if($null -ne $NativeResult){$NativeResult.code=1};return}
    exit 1
}
