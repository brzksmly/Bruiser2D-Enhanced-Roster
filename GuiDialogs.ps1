# Interactive frontend for the same existing backend Read-Choice contracts.
. (Join-Path $PSScriptRoot 'GuiTheme.ps1')
. (Join-Path $PSScriptRoot 'GuiProcess.ps1')
$script:GuiPage='Setup'
$script:GuiNotes=New-Object 'System.Collections.Generic.List[string]'
$script:GuiOptions=New-Object 'System.Collections.Generic.List[object]'
function Add-ModGuiNote([string]$Message){
    if(![string]::IsNullOrWhiteSpace($Message)){
        $script:GuiNotes.Add($Message)
        if($script:GuiNotes.Count -gt 600){$script:GuiNotes.RemoveAt(0)}
    }
}
function Set-ModGuiPage([string]$Title){
    if($Title -eq 'Experimental Hot Reload'){$Title='Hot Reload (Experimental)'}
    $script:GuiPage=$Title;$script:GuiNotes.Clear();$script:GuiOptions.Clear()
}
function Add-ModGuiOption([string]$Key,[string]$Label,[string]$HelpText){
    $script:GuiOptions.Add([pscustomobject]@{key=$Key;label=$Label;help=$HelpText})
}
# Existing scripts use these direct presentation cmdlets in addition to Show-Note.
# Override only in GUI workers; do not emit pipeline objects or use the console.
function Write-Host {
    param([Parameter(Position=0,ValueFromRemainingArguments=$true)][object]$Object,[ConsoleColor]$ForegroundColor=[ConsoleColor]::Gray,[switch]$NoNewline)
    $message=([string[]]@($Object)) -join ' '
    $level='INFO';if($ForegroundColor -eq 'Red'){$level='ERROR'}elseif($ForegroundColor -eq 'Yellow'){$level='WARN'}elseif($ForegroundColor -eq 'Green'){$level='OK'}
    Add-ModGuiNote $message
    if($message){Write-ModLog $message $level}
}
function Write-Warning {
    param([Parameter(Position=0,Mandatory=$true)][string]$Message)
    Add-ModGuiNote ('Warning: '+$Message);Write-ModLog $Message 'WARN'
}
function New-ModPrompt([string]$Prompt,[int]$Height=550){
    $form=New-ModGuiForm $script:GuiPage 760 $Height
    $form.MinimumSize=[System.Drawing.Size]::new(540,430)
    # Never let the window close button silently choose an affirmative answer.
    $form.ControlBox=$false
    $root=New-ModGuiTable 1 4
    Add-ModGuiRow $root 'AutoSize';Add-ModGuiRow $root 'Percent' 45
    Add-ModGuiRow $root 'Percent' 55;Add-ModGuiRow $root 'AutoSize'
    $head=New-Object System.Windows.Forms.TableLayoutPanel
    $head.ColumnCount=1;$head.RowCount=2;$head.AutoSize=$true;$head.Dock='Top'
    if($script:GuiPage -eq 'Hot Reload (Experimental)'){
        $title=New-Object System.Windows.Forms.FlowLayoutPanel
        $title.AutoSize=$true;$title.WrapContents=$false;$title.Dock='Top'
        $main=New-ModGuiLabel 'Hot Reload' 18 -Bold
        $main.Margin=[System.Windows.Forms.Padding]::new(5,5,0,5)
        $warning=New-ModGuiLabel '(Experimental)' 18 -Bold
        $warning.Margin=[System.Windows.Forms.Padding]::new(0,5,5,5)
        $warning.ForeColor=[System.Drawing.Color]::FromArgb(244,99,103)
        $title.Controls.Add($main);$title.Controls.Add($warning)
    }else{
        $title=New-ModGuiLabel $script:GuiPage 18 -Bold;$title.ForeColor=$script:ModGuiAccent
    }
    $question=New-ModGuiLabel $Prompt 11 -Bold;$question.MaximumSize=[System.Drawing.Size]::new(680,0)
    $head.Controls.Add($title,0,0);$head.Controls.Add($question,0,1)
    $root.Controls.Add($head,0,0)
    $notes=New-ModGuiTextArea ($script:GuiNotes -join [Environment]::NewLine)
    $notes.Font=[System.Drawing.Font]::new('Segoe UI',10)
    $root.Controls.Add($notes,0,1)
    $form.Controls.Add($root)
    return [pscustomobject]@{form=$form;root=$root;notes=$notes}
}
function Get-ModGuiChoiceRows([string[]]$Allowed){
    $seen=@{}
    foreach($opt in $script:GuiOptions){
        if($Allowed -contains $opt.key -and !$seen.ContainsKey($opt.key)){$seen[$opt.key]=$true;$opt}
    }
    foreach($k in $Allowed){
        if($seen.ContainsKey($k) -or ($k -eq 'apply' -and $seen.ContainsKey('1'))){continue}
        $name=switch($k){'Y'{'Yes'} 'N'{'No / keep unchanged'} '0'{'Cancel / return'} '1'{'Continue / ready'} default{$k}}
        [pscustomobject]@{key=$k;label=$name;help=''}
    }
}
function Show-ModGuiChoice([string]$Prompt,[string[]]$Allowed,[string]$Default){
    $displayPrompt=$Prompt -replace '\s*\(Y/N, Enter = [YN]\)\s*$','' -replace '\s*\(Enter = [^)]*\)\s*$',''
    if($displayPrompt -match '^Choose (?:\d|an option)'){$displayPrompt='Choose an option below.'}
    elseif($Prompt -match '^Press Enter when (ready|closed)'){$displayPrompt='Select Continue when ready, or Cancel to stop.'}
    $window=New-ModPrompt $displayPrompt
    $f=$window.form;$r=$window.root
    $f.Tag=$null
    # Yes/No confirmations use two explicit buttons. All other choices use
    # named list items; nothing can be accepted simply by closing the form.
    if($Allowed.Count -eq 2 -and $Allowed -contains 'Y' -and $Allowed -contains 'N'){
        $r.RowStyles[1].Height=100;$r.RowStyles[2].Height=0
        $row=New-Object System.Windows.Forms.FlowLayoutPanel;$row.Dock='Fill';$row.AutoSize=$true
        foreach($key in @('N','Y')){
            $name='No / cancel';if($key -eq 'Y'){$name='Yes'}
            $b=New-ModGuiButton $name -Primary:($key -eq 'Y')
            $b.Tag=$key
            $b.Add_Click({param($sender,$e);$parent=$sender.FindForm();$parent.Tag=[string]$sender.Tag;$parent.Close()})
            $row.Controls.Add($b)
            if($key -eq 'N'){$f.AcceptButton=$b;$f.CancelButton=$b}
        }
        $r.Controls.Add($row,0,3)
    }else{
        $rows=@(Get-ModGuiChoiceRows $Allowed)
        $list=New-Object System.Windows.Forms.ListBox;$list.Dock='Fill';$list.HorizontalScrollbar=$true
        Set-ModGuiInputTheme $list
        $list.Tag=$rows
        foreach($row in $rows){[void]$list.Items.Add($row.label)}
        $stack=New-ModGuiTable 1 2;$stack.Padding=[System.Windows.Forms.Padding]::new(0)
        Add-ModGuiRow $stack 'Percent' 100;Add-ModGuiRow $stack 'Absolute' 52
        $stack.Controls.Add($list,0,0)
        $help=New-ModGuiLabel '' 9 -Muted;$help.AutoSize=$false;$help.Dock='Fill'
        $stack.Controls.Add($help,0,1);$r.Controls.Add($stack,0,2)
        $buttons=New-Object System.Windows.Forms.FlowLayoutPanel;$buttons.AutoSize=$true;$buttons.Dock='Fill'
        $go=New-ModGuiButton 'Continue with selected option' -Primary;$go.Enabled=$false
        $go.Tag=$list
        $list.Add_SelectedIndexChanged(({param($sender,$e);$go.Enabled=($sender.SelectedIndex -ge 0);if($sender.SelectedIndex -ge 0){$help.Text=[string]$sender.Tag[$sender.SelectedIndex].help}}).GetNewClosure())
        $go.Add_Click({param($sender,$e);$l=$sender.Tag;if($l.SelectedIndex -ge 0){$parent=$sender.FindForm();$parent.Tag=[string]$l.Tag[$l.SelectedIndex].key;$parent.Close()}})
        $buttons.Controls.Add($go)
        $r.Controls.Add($buttons,0,3)
    }
    $f.Add_FormClosing({param($sender,$e);if($null -eq $sender.Tag){$e.Cancel=$true}})
    $f.Add_Shown(({param($sender,$e);$window.notes.SelectionStart=$window.notes.TextLength;$window.notes.ScrollToCaret();$sender.WindowState=[System.Windows.Forms.FormWindowState]::Normal;$sender.TopMost=$true;$sender.BringToFront();$sender.Activate();$sender.TopMost=$false}).GetNewClosure())
    try{[void]$f.ShowDialog();return [string]$f.Tag}finally{$f.Dispose();$script:GuiOptions.Clear()}
}
function Show-ModGuiBatch($Candidates,[string]$Action,[int]$MaxCount,[bool]$AllowAll){
    $window=New-ModPrompt "Select fighters to $Action. Maximum: $MaxCount" 610
    $f=$window.form;$r=$window.root;$f.Tag=$null
    $r.RowStyles[1].Height=26;$r.RowStyles[2].Height=74
    $list=New-Object System.Windows.Forms.CheckedListBox
    Set-ModGuiInputTheme $list
    $list.Dock='Fill';$list.CheckOnClick=$true;$list.HorizontalScrollbar=$true
    foreach($entry in $Candidates){
        $line=[string]$entry.name;if($Action -eq 'Add' -and $entry.file){$line+='  |  '+[string]$entry.file}
        [void]$list.Items.Add($line)
    }
    $r.Controls.Add($list,0,2)
    $buttons=New-Object System.Windows.Forms.FlowLayoutPanel;$buttons.AutoSize=$true;$buttons.Dock='Fill'
    $go=New-ModGuiButton ("$Action selected") -Primary
    $go.Add_Click(({
        $indices=@($list.CheckedIndices)
        if($indices.Count -lt 1 -or $indices.Count -gt $MaxCount){
            [void][System.Windows.Forms.MessageBox]::Show($f,"Select 1 to $MaxCount fighters.",'Selection limit','OK','Information');return
        }
        $f.Tag=(@($indices | ForEach-Object {[string]($_+1)}) -join ',');$f.Close()
    }).GetNewClosure())
    $buttons.Controls.Add($go)
    if($AllowAll){$all=New-ModGuiButton 'Select all';$all.Add_Click(({for($i=0;$i -lt $list.Items.Count;$i++){$list.SetItemChecked($i,$true)}}).GetNewClosure());$buttons.Controls.Add($all)}
    $cancel=New-ModGuiButton 'Cancel';$cancel.Add_Click(({$f.Tag='0';$f.Close()}).GetNewClosure());$buttons.Controls.Add($cancel)
    $r.Controls.Add($buttons,0,3);$f.CancelButton=$cancel
    $f.Add_FormClosing({param($sender,$e);if($null -eq $sender.Tag){$e.Cancel=$true}})
    $f.Add_Shown({param($sender,$e);Show-ModGuiForeground $sender})
    try{[void]$f.ShowDialog();return [string]$f.Tag}finally{$f.Dispose();$script:GuiOptions.Clear()}
}
