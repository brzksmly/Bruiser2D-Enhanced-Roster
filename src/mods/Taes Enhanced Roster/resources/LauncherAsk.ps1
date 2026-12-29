# Questions and messages inside the launcher window. Nothing here opens another window.
# Actions run in a hidden process. It leaves its question as a small file in the ask folder,
# the launcher shows it in this panel, and the answer goes back the same way.
$script:guiAskDir=Join-Path ([IO.Path]::GetTempPath()) ('TaeRosterAsk-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($script:guiAskDir)
$env:TAE_ROSTER_ASK=$script:guiAskDir;$env:TAE_ROSTER_ASK_PID=[string]$PID
$script:guiAsk=$null;$script:guiAskAnswer=$null;$script:guiAskFilter=$null
$script:guiAskPanel=New-Object System.Windows.Forms.Panel
$script:guiAskPanel.BackColor=$script:ModGuiSurface;$script:guiAskPanel.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
$script:guiAskPanel.Visible=$false;$form.Controls.Add($script:guiAskPanel)
$script:guiAskTitle=New-ModGuiLabel 'Session Activity' 13 -Bold;$script:guiAskTitle.AutoSize=$false;$script:guiAskTitle.AutoEllipsis=$true
$script:guiAskText=New-ModGuiLabel '' 10 -Bold;$script:guiAskText.AutoSize=$false;$script:guiAskText.UseMnemonic=$false
$script:guiAskText.ForeColor=[System.Drawing.Color]::FromArgb(242,201,76)
$script:guiAskHelp=New-ModGuiLabel '' 9 -Muted;$script:guiAskHelp.AutoSize=$false;$script:guiAskHelp.UseMnemonic=$false
$script:guiAskNotes=New-ModGuiTextArea '';$script:guiAskNotes.Font=[System.Drawing.Font]::new('Segoe UI',9);$script:guiAskNotes.Dock='None'
$script:guiAskList=New-Object System.Windows.Forms.ListBox
$script:guiAskChecks=New-Object System.Windows.Forms.CheckedListBox;$script:guiAskChecks.CheckOnClick=$true
foreach($list in @($script:guiAskList,$script:guiAskChecks)){Set-ModGuiInputTheme $list;$list.IntegralHeight=$false}
$script:guiAskChecks.HorizontalScrollbar=$true
$script:guiAskButtons=@(1,2,3 | ForEach-Object {$button=New-ModGuiButton '';$button.AutoSize=$false;$button.UseMnemonic=$false;Add-ModLockedText $button;$button.Add_Click({param($sender,$e);Submit-ModAsk ([string]$sender.Tag)});$button})
foreach($control in @($script:guiAskTitle,$script:guiAskText,$script:guiAskHelp,$script:guiAskNotes,$script:guiAskList,$script:guiAskChecks)+$script:guiAskButtons){$script:guiAskPanel.Controls.Add($control)}
if(!('TaeAskFilter' -as [type])){
    # While a question waits, clicks and keys only reach the question, like a dialog without the window.
    # If this PC blocks it, questions still work; the rest of the window is just not held.
    try{
    $refs=@([System.Windows.Forms.Form].Assembly.Location,[System.Windows.Forms.Message].Assembly.Location,[System.ComponentModel.Component].Assembly.Location) | Select-Object -Unique
    Add-Type -ReferencedAssemblies $refs -IgnoreWarnings -WarningAction SilentlyContinue -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Windows.Forms;
public class TaeAskFilter : IMessageFilter {
    [DllImport("user32.dll")] static extern bool IsChild(IntPtr parent, IntPtr child);
    IntPtr panel;
    public TaeAskFilter(IntPtr handle) { panel = handle; }
    public bool PreFilterMessage(ref Message m) {
        bool mouse = m.Msg >= 0x201 && m.Msg <= 0x20E;
        bool key = m.Msg >= 0x100 && m.Msg <= 0x108;
        if (!mouse && !key) return false;
        return m.HWnd != panel && !IsChild(panel, m.HWnd);
    }
}
'@
    }catch{Write-ModLog ('Question focus helper: '+$_.Exception.Message) 'WARN'}
}
function Place-ModAsk {
    if($null -eq $script:guiAsk){return}
    # Over Session Activity, or over the editor on Create Boxer, where Session Activity is hidden.
    $area=$script:guiSessionCard.Bounds
    if($script:guiActivePage -eq 'Custom'){$area=$form.RectangleToClient($script:guiInlineHost.RectangleToScreen([System.Drawing.Rectangle]::new(-1,-1,$script:guiInlineHost.Width,$script:guiInlineHost.Height)))}
    $panel=$script:guiAskPanel;$panel.Bounds=$area
    $w=$panel.ClientSize.Width-26;$bottom=$panel.ClientSize.Height-12
    $script:guiAskTitle.SetBounds(12,8,$w,29)
    $flags=[System.Windows.Forms.TextFormatFlags]::WordBreak -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
    $size=[System.Windows.Forms.TextRenderer]::MeasureText($script:guiAskText.Text,$script:guiAskText.Font,[System.Drawing.Size]::new($w-12,2000),$flags)
    $high=[Math]::Min([Math]::Max(22,$size.Height+4),[int]($bottom*0.4))
    $script:guiAskText.SetBounds(12,41,$w,$high);$y=41+$high+8
    $list=$null
    if($script:guiAsk.kind -eq 'List'){$list=$script:guiAskList}elseif($script:guiAsk.kind -eq 'Batch'){$list=$script:guiAskChecks}
    if($null -ne $list){
        $room=[Math]::Max(60,$bottom-$y-46);$need=$list.Items.Count*$list.ItemHeight+10;$cap=[int]($room*0.6);if(!$script:guiAskNotes.Text){$cap=$room-44}
        $tall=[Math]::Max(48,[Math]::Min($need,$cap));$list.SetBounds(12,$y,$w,$tall);$y+=$tall+6
        if($script:guiAsk.kind -eq 'List'){$script:guiAskHelp.SetBounds(12,$y,$w,34);$y+=36}
    }
    $x=12
    foreach($button in $script:guiAskButtons){if($button.Text){$wide=[Math]::Max(112,[System.Windows.Forms.TextRenderer]::MeasureText($button.Text,$button.Font).Width+24);$button.SetBounds($x,$y,$wide,38);$x+=$wide+10}}
    $y+=48;$rest=$bottom-$y
    $script:guiAskNotes.Visible=($rest -ge 36 -and [bool]$script:guiAskNotes.Text)
    if($rest -ge 36){$script:guiAskNotes.SetBounds(12,$y,$w,$rest)}
    $panel.BringToFront()
}
function Open-ModAsk($Ask){
    # kind: YesNo, List, Batch or Notice. A question already on screen is never replaced.
    if($null -ne $script:guiAsk -and $script:guiAsk.kind -ne 'Notice'){return $false}
    $script:guiAsk=$Ask;$script:guiAskAnswer=$null
    $title=[string]$Ask.page;if(!$title){$title='Session Activity'};$script:guiAskTitle.Text=$title
    $script:guiAskText.Text=[string]$Ask.prompt;$script:guiAskHelp.Text=''
    $notes=[string]$Ask.notes;if(!$notes){$notes=$script:guiLogBox.Text};$script:guiAskNotes.Text=$notes
    $script:guiAskList.Visible=($Ask.kind -eq 'List');$script:guiAskHelp.Visible=($Ask.kind -eq 'List');$script:guiAskChecks.Visible=($Ask.kind -eq 'Batch')
    $script:guiAskList.Items.Clear();$script:guiAskChecks.Items.Clear()
    $names=@(switch($Ask.kind){
        'YesNo'{,@('Yes','Y');,@('No','N')}
        'List'{,@('Continue','#pick')}
        'Batch'{,@(([string]$Ask.action+' Selected'),'#checked');if($Ask.all){,@('Select All','#all')};,@('Cancel','0')}
        default{if($Ask.news){,@('Dismiss','#news')}else{,@('OK','OK')}}
    })
    for($i=0;$i -lt 3;$i++){
        $button=$script:guiAskButtons[$i];$button.Visible=($i -lt $names.Count);$button.Text='';$button.Enabled=$true
        if($i -lt $names.Count){$button.Text=$names[$i][0];$button.Tag=$names[$i][1];Set-ModGuiButtonTheme $button ($i -eq 0)}
    }
    if($Ask.kind -eq 'List'){foreach($row in @($Ask.rows)){[void]$script:guiAskList.Items.Add([string]$row.label)};$script:guiAskButtons[0].Enabled=$false;Set-ModGuiButtonTheme $script:guiAskButtons[0] $false}
    if($Ask.kind -eq 'Batch'){foreach($row in @($Ask.rows)){[void]$script:guiAskChecks.Items.Add([string]$row.label)}}
    $script:guiAskPanel.Visible=$true;Place-ModAsk
    $script:guiAskNotes.SelectionStart=$script:guiAskNotes.TextLength;if($Ask.news){$script:guiAskNotes.SelectionStart=0};$script:guiAskNotes.SelectionLength=0;$script:guiAskNotes.ScrollToCaret()
    if($Ask.kind -ne 'Notice'){
        # Enter picks the safe answer unless the question says otherwise.
        $first=$script:guiAskButtons[0]
        if($Ask.kind -eq 'YesNo' -and [string]$Ask.default -ne 'Y'){$first=$script:guiAskButtons[1]}
        elseif($Ask.kind -eq 'List'){$first=$script:guiAskList}elseif($Ask.kind -eq 'Batch'){$first=$script:guiAskChecks}
        [void]$first.Focus()
        $type='TaeAskFilter' -as [type]
        if($null -ne $type){$script:guiAskFilter=[Activator]::CreateInstance($type,@($script:guiAskPanel.Handle));[System.Windows.Forms.Application]::AddMessageFilter($script:guiAskFilter)}
    }
    return $true
}
function Close-ModAsk {
    if($null -ne $script:guiAskFilter){[System.Windows.Forms.Application]::RemoveMessageFilter($script:guiAskFilter);$script:guiAskFilter=$null}
    $script:guiAsk=$null;$script:guiAskPanel.Visible=$false
}
function Submit-ModAsk([string]$Answer){
    $ask=$script:guiAsk
    if($null -eq $ask){return}
    if($Answer -eq '#news'){try{[IO.File]::WriteAllText($script:guiNewsSeen,$script:ModVersion)}catch{Write-ModLog ('Version changes: '+$_.Exception.Message) 'WARN'}}
    if($Answer -eq '#all'){for($i=0;$i -lt $script:guiAskChecks.Items.Count;$i++){$script:guiAskChecks.SetItemChecked($i,$true)};return}
    if($Answer -eq '#pick'){
        if($script:guiAskList.SelectedIndex -lt 0){return}
        $Answer=[string]@($ask.rows)[$script:guiAskList.SelectedIndex].key
    }
    if($Answer -eq '#checked'){
        $picked=@($script:guiAskChecks.CheckedIndices)
        if($picked.Count -lt 1 -or $picked.Count -gt [int]$ask.max){$script:guiAskText.Text="$($ask.prompt)`nSelect 1 to $($ask.max) fighters.";Place-ModAsk;return}
        $Answer=(@($picked | ForEach-Object {[string]($_+1)}) -join ',')
    }
    if($ask.reply){
        try{$part=[string]$ask.reply+'.part';[IO.File]::WriteAllText($part,$Answer);[IO.File]::Move($part,[string]$ask.reply)}
        catch{Write-ModLog ('Answer could not be sent: '+$_.Exception.Message) 'WARN'}
    }
    $script:guiAskAnswer=$Answer;Close-ModAsk
}
$script:guiAskList.Add_SelectedIndexChanged({
    if($null -eq $script:guiAsk -or $script:guiAsk.kind -ne 'List'){return}
    $on=($script:guiAskList.SelectedIndex -ge 0);$script:guiAskHelp.Text=''
    if($on){$script:guiAskHelp.Text=[string]@($script:guiAsk.rows)[$script:guiAskList.SelectedIndex].help}
    if($script:guiAskButtons[0].Enabled -ne $on){$script:guiAskButtons[0].Enabled=$on;Set-ModGuiButtonTheme $script:guiAskButtons[0] $on}
})
$script:guiAskList.Add_DoubleClick({Submit-ModAsk '#pick'})
$form.Add_SizeChanged({Place-ModAsk})
# A yes/no question from the launcher itself. Waits here for the answer; the window keeps working.
function Confirm-ModAsk([string]$Question,[string]$Title='',[string]$Default='N'){
    if(!(Open-ModAsk ([pscustomobject]@{kind='YesNo';page=$Title;prompt=$Question;notes='';default=$Default;reply=''}))){return $false}
    $mine=$script:guiAsk
    while($script:guiAsk -eq $mine -and !$form.IsDisposed){[System.Windows.Forms.Application]::DoEvents();[Threading.Thread]::Sleep(15)}
    return ($script:guiAskAnswer -eq 'Y')
}
function Show-ModNotice([string]$Message,[string]$Title=''){
    Write-ModLog ($Message -replace '\r?\n',' ')
    [void](Open-ModAsk ([pscustomobject]@{kind='Notice';page=$Title;prompt=$Message;notes='';default='';reply=''}))
}
# Called by the launcher timer while an action runs.
function Sync-ModAsk {
    if($null -eq $script:guiJob){
        if($null -ne $script:guiAsk -and $script:guiAsk.reply){Close-ModAsk}
        return
    }
    if($null -ne $script:guiAsk -and $script:guiAsk.kind -ne 'Notice'){return}
    foreach($file in @([IO.Directory]::GetFiles($script:guiAskDir,'ask-*.json'))){
        try{
            $ask=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file));[IO.File]::Delete($file)
            if(!(Open-ModAsk $ask)){return}
            $script:guiActivityLabel.Text='Waiting for your answer.'
            if([System.Windows.Forms.Form]::ActiveForm -ne $form){
                # Come forward once, for example over the game. Never stays on top.
                if($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized){$form.WindowState=[System.Windows.Forms.FormWindowState]::Normal}
                $form.TopMost=$true;$form.BringToFront();$form.Activate();$form.TopMost=$false
            }
            return
        }catch{Write-ModLog ('Question could not be shown: '+$_.Exception.Message) 'WARN'}
    }
}
function Remove-ModAskFolder {try{[IO.Directory]::Delete($script:guiAskDir,$true)}catch{}}
