# Original monochrome desktop launcher theme; no third-party branding or UI artwork.
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$script:ModGuiInk=[System.Drawing.Color]::FromArgb(241,241,243)
$script:ModGuiPaper=[System.Drawing.Color]::FromArgb(23,23,25)
$script:ModGuiSurface=[System.Drawing.Color]::FromArgb(33,33,36)
$script:ModGuiInput=[System.Drawing.Color]::FromArgb(27,27,30)
$script:ModGuiAccent=[System.Drawing.Color]::FromArgb(242,242,244)
$script:ModGuiAccentInk=[System.Drawing.Color]::FromArgb(21,21,23)
$script:ModGuiMuted=[System.Drawing.Color]::FromArgb(168,168,176)
$script:ModGuiLine=[System.Drawing.Color]::FromArgb(59,59,65)
$script:ModGuiRed=[System.Drawing.Color]::FromArgb(192,94,92)
$script:ModGuiBlue=[System.Drawing.Color]::FromArgb(119,175,167)
function New-ModGuiForm([string]$Title,[int]$Width,[int]$Height){
    $form=New-Object System.Windows.Forms.Form
    $form.Text='Tae''s Enhanced Bruiser2D | '+$Title
    $form.StartPosition='CenterScreen'
    $iconPath=Join-Path $PSScriptRoot 'BruiserLogo.ico'
    if(Test-Path -LiteralPath $iconPath -PathType Leaf){
        try{$form.Icon=[System.Drawing.Icon]::new($iconPath);$form.ShowIcon=$true}catch{}
    }
    $form.ClientSize=[System.Drawing.Size]::new($Width,$Height)
    $form.AutoScaleMode='Dpi'
    $form.Font=[System.Drawing.Font]::new('Segoe UI',10)
    $form.ForeColor=$script:ModGuiInk
    $form.BackColor=$script:ModGuiPaper
    return $form
}
function New-ModGuiLabel([string]$Text,[int]$Size=10,[switch]$Bold,[switch]$Muted){
    $label=New-Object System.Windows.Forms.Label
    $label.Text=$Text;$label.AutoSize=$true
    $label.Margin=[System.Windows.Forms.Padding]::new(5,5,5,5)
    $style=[System.Drawing.FontStyle]::Regular;if($Bold){$style=[System.Drawing.FontStyle]::Bold}
    $label.Font=[System.Drawing.Font]::new('Segoe UI',$Size,$style)
    $label.ForeColor=$script:ModGuiInk
    if($Muted){$label.ForeColor=$script:ModGuiMuted}
    return $label
}
function Set-ModGuiButtonTheme($Button,[bool]$Primary=$false){
    $Button.FlatStyle=[System.Windows.Forms.FlatStyle]::Flat
    $Button.UseVisualStyleBackColor=$false
    $Button.Font=[System.Drawing.Font]::new('Segoe UI',10,[System.Drawing.FontStyle]::Bold)
    $Button.FlatAppearance.BorderSize=1
    $Button.FlatAppearance.BorderColor=$script:ModGuiLine
    $Button.FlatAppearance.MouseOverBackColor=[System.Drawing.Color]::FromArgb(48,48,54)
    $Button.FlatAppearance.MouseDownBackColor=[System.Drawing.Color]::FromArgb(63,63,70)
    if($Primary){
        $Button.BackColor=$script:ModGuiAccent;$Button.ForeColor=$script:ModGuiAccentInk
        $Button.FlatAppearance.BorderColor=$script:ModGuiAccent
        $Button.FlatAppearance.MouseOverBackColor=[System.Drawing.Color]::FromArgb(255,255,255)
        $Button.FlatAppearance.MouseDownBackColor=[System.Drawing.Color]::FromArgb(213,213,218)
    }else{$Button.BackColor=$script:ModGuiSurface;$Button.ForeColor=$script:ModGuiInk}
}
function New-ModGuiButton([string]$Text,[switch]$Primary){
    $b=New-Object System.Windows.Forms.Button
    $b.Text=$Text;$b.AutoSize=$true
    $b.MinimumSize=[System.Drawing.Size]::new(112,38)
    $b.Margin=[System.Windows.Forms.Padding]::new(5,4,5,4)
    Set-ModGuiButtonTheme $b ([bool]$Primary)
    return $b
}
function New-ModGuiTable([int]$Columns,[int]$Rows){
    $t=New-Object System.Windows.Forms.TableLayoutPanel
    $t.ColumnCount=$Columns;$t.RowCount=$Rows;$t.Dock='Fill'
    $t.Padding=[System.Windows.Forms.Padding]::new(12)
    return $t
}
function Add-ModGuiRow($Table,[string]$Type,[float]$Size=0){
    [void]$Table.RowStyles.Add([System.Windows.Forms.RowStyle]::new(([System.Windows.Forms.SizeType]$Type),$Size))
}
function New-ModGuiTextArea([string]$Text){
    $box=New-Object System.Windows.Forms.TextBox
    $box.Multiline=$true;$box.ReadOnly=$true;$box.WordWrap=$true;$box.ScrollBars='Vertical'
    $box.BackColor=$script:ModGuiInput;$box.ForeColor=$script:ModGuiInk
    $box.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
    $box.Dock='Fill';$box.Text=$Text
    return $box
}
function Set-ModGuiInputTheme($Control){
    $Control.BackColor=$script:ModGuiInput;$Control.ForeColor=$script:ModGuiInk
    if($Control -is [System.Windows.Forms.ComboBox]){$Control.FlatStyle=[System.Windows.Forms.FlatStyle]::Flat}
    elseif($Control -is [System.Windows.Forms.TextBoxBase] -or $Control -is [System.Windows.Forms.ListBox] -or $Control -is [System.Windows.Forms.NumericUpDown]){$Control.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle}
}
function Set-ModGuiTabs($Tabs,[int]$Width=150){
    $Tabs.DrawMode=[System.Windows.Forms.TabDrawMode]::OwnerDrawFixed
    $Tabs.SizeMode=[System.Windows.Forms.TabSizeMode]::Fixed
    $Tabs.ItemSize=[System.Drawing.Size]::new($Width,38)
    $Tabs.Font=[System.Drawing.Font]::new('Segoe UI',10,[System.Drawing.FontStyle]::Bold)
    # Use colors from the controller Tag, keeping the renderer independent of scope.
    $Tabs.Tag=[pscustomobject]@{surface=$script:ModGuiSurface;paper=$script:ModGuiPaper;ink=$script:ModGuiInk;accent=$script:ModGuiAccent;accentInk=$script:ModGuiAccentInk;muted=$script:ModGuiMuted}
    $Tabs.Add_DrawItem({
        param($sender,$e)
        if($e.Index -lt 0 -or $e.Index -ge $sender.TabCount){return}
        $c=$sender.Tag;$rect=$e.Bounds
        $selected=($sender.SelectedIndex -eq $e.Index)
        $bg=$c.surface;$fg=$c.muted;if($selected){$bg=$c.accent;$fg=$c.accentInk}
        $brush=[System.Drawing.SolidBrush]::new($bg)
        $line=[System.Drawing.SolidBrush]::new($c.accent)
        try{
            $e.Graphics.FillRectangle($brush,$rect)
            if($selected){$e.Graphics.FillRectangle($line,$rect.X,$rect.Bottom-2,$rect.Width,2)}
            $flags=[System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis
            [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics,$sender.TabPages[$e.Index].Text,$sender.Font,$rect,$fg,$flags)
        }finally{$brush.Dispose();$line.Dispose()}
    })
}
function Show-ModGuiForeground($Window){
    # Bring a newly opened action window up once; never leave it topmost.
    try{
        $Window.WindowState=[System.Windows.Forms.FormWindowState]::Normal
        $Window.TopMost=$true
        $Window.BringToFront();$Window.Activate()
        $Window.TopMost=$false
    }catch{}
}
function Hide-ModOwnedConsole {
    # Used only in a dedicated directly launched creator process.
    try{
        if(!('TaeRosterOwnedConsole' -as [type])){
            Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class TaeRosterOwnedConsole { [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow); }'
        }
        $handle=[TaeRosterOwnedConsole]::GetConsoleWindow()
        if($handle -ne [IntPtr]::Zero){[void][TaeRosterOwnedConsole]::ShowWindowAsync($handle,0)}
    }catch{}
}
