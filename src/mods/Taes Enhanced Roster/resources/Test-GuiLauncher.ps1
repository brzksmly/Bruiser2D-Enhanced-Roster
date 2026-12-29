# This synthetic fixture never accesses game files or changes a roster.
# Run in Windows PowerShell 5.1 with -NoProfile -STA.
param([switch]$TestInline)
$ErrorActionPreference='Stop'
function Assert-GuiTest([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
foreach($file in @(Get-ChildItem -LiteralPath $PSScriptRoot -File | Where-Object {$_.Extension -in @('.ps1','.psm1')})){
    $tokens=$null;$errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
    Assert-GuiTest ($errors.Count -eq 0) ("PowerShell parse failure: "+$file.Name+' '+($errors -join '; '))
}
. (Join-Path $PSScriptRoot 'GuiProcess.ps1')
Assert-GuiTest ((ConvertTo-ModWindowsArg 'C:\My Games\Bruisers') -ceq '"C:\My Games\Bruisers"') 'Space-containing argument was not quoted.'
Assert-GuiTest ((ConvertTo-ModWindowsArg 'C:\My Games\') -ceq '"C:\My Games\\"') 'Trailing backslash escaping failed.'
Assert-GuiTest ((ConvertTo-ModWindowsArg 'A"B') -ceq '"A\"B"') 'Quote escaping failed.'
# Build only synthetic question data (not a running launcher session).
Add-Type -AssemblyName System.Windows.Forms;Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot 'GuiDialogs.ps1')
function Write-ModLog {param($Message,$Level)}
Set-ModGuiPage 'Synthetic confirmation'
Add-ModGuiNote 'This is only a UI test. No game data is loaded.'
Add-ModGuiOption '2' 'Skip' ''
Add-ModGuiOption '1' 'Apply example' 'Synthetic selection.'
$rows=@(Get-ModGuiChoiceRows @('1','2','apply'))
Assert-GuiTest ($rows.Count -eq 2 -and $rows[0].key -eq '2' -and $rows[1].key -eq '1') 'Named choice mapping or alias handling changed.'
Set-ModGuiPage 'Synthetic confirmation'
$rows=@(Get-ModGuiChoiceRows @('Y','N'))
Assert-GuiTest ($rows.Count -eq 2 -and $rows[0].key -eq 'Y' -and $rows[1].key -eq 'N') 'Confirmation mapping changed.'
# Questions go to the launcher as a file and come back as an answer; no window opens here.
$askDir=Join-Path ([IO.Path]::GetTempPath()) ('TaeAskTest-'+[Guid]::NewGuid().ToString('N'));$oldAsk=$env:TAE_ROSTER_ASK;$oldPid=$env:TAE_ROSTER_ASK_PID
$shell=$null
try{
    [void][IO.Directory]::CreateDirectory($askDir);$env:TAE_ROSTER_ASK=$askDir;$env:TAE_ROSTER_ASK_PID=[string]$PID
    $seen=[hashtable]::Synchronized(@{asks=(New-Object Collections.ArrayList)})
    $shell=[PowerShell]::Create().AddScript({
        param($Dir,$Seen,$Answers)
        foreach($answer in $Answers){
            $file=$null
            for($i=0;$i -lt 300 -and !$file;$i++){$file=[IO.Directory]::GetFiles($Dir,'ask-*.json') | Select-Object -First 1;Start-Sleep -Milliseconds 20}
            $ask=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file));[IO.File]::Delete($file);[void]$Seen.asks.Add($ask)
            [IO.File]::WriteAllText($ask.reply,$answer)
        }
    }).AddArgument($askDir).AddArgument($seen).AddArgument(@('Y','2','1,2'))
    $async=$shell.BeginInvoke()
    Set-ModGuiPage 'Load CustomBoxers';Add-ModGuiNote 'Delete: Example "One"'
    Assert-GuiTest ((Show-ModGuiChoice 'Delete these 1 boxer(s)? (Y/N, Enter = N)' @('Y','N') 'N') -ceq 'Y') 'A yes/no answer was lost.'
    Add-ModGuiOption '1' 'First' 'Help one';Add-ModGuiOption '2' 'Second' 'Help two'
    Assert-GuiTest ((Show-ModGuiChoice 'Choose 1 or 2 (Enter = 2)' @('1','2') '2') -ceq '2') 'A list answer was lost.'
    Assert-GuiTest ((Show-ModGuiBatch @([pscustomobject]@{name='A';file='a.json'},[pscustomobject]@{name='B';file='b.json'}) 'Add' 2 $true) -ceq '1,2') 'A batch answer was lost.'
    [void]$shell.EndInvoke($async);$asks=@($seen.asks)
    Assert-GuiTest ($asks.Count -eq 3 -and $asks[0].kind -eq 'YesNo' -and $asks[0].default -eq 'N' -and $asks[0].prompt -ceq 'Delete these 1 boxer(s)?' -and $asks[0].notes -match 'Example "One"') 'The question was changed on the way.'
    Assert-GuiTest ($asks[1].kind -eq 'List' -and @($asks[1].rows).Count -eq 2 -and $asks[1].rows[1].key -eq '2' -and $asks[1].rows[1].help -eq 'Help two' -and $asks[2].kind -eq 'Batch' -and $asks[2].max -eq 2) 'The choices were changed on the way.'
    $env:TAE_ROSTER_ASK_PID='2147483646';$stopped=$false
    try{[void](Show-ModGuiChoice 'Closed launcher?' @('Y','N') 'N')}catch{$stopped=$true}
    Assert-GuiTest $stopped 'An action went on without its launcher.'
}finally{
    if($null -ne $shell){$shell.Dispose()}
    $env:TAE_ROSTER_ASK=$oldAsk;$env:TAE_ROSTER_ASK_PID=$oldPid
    if(Test-Path -LiteralPath $askDir){Remove-Item -LiteralPath $askDir -Recurse -Force}
}
# The question panel itself, on a small stand-in window that is never shown.
. (Join-Path $PSScriptRoot 'GuiTheme.ps1')
$form=New-Object System.Windows.Forms.Form;$form.ClientSize=[System.Drawing.Size]::new(1180,760)
$timer=$null
try{
    function Add-ModLockedText($Button){}
    $script:guiSessionCard=New-Object System.Windows.Forms.Panel;$script:guiSessionCard.SetBounds(738,321,422,361)
    $script:guiInlineHost=New-Object System.Windows.Forms.Panel;$script:guiInlineHost.SetBounds(392,171,768,513)
    $script:guiLogBox=New-ModGuiTextArea 'Example activity';$script:guiActivityLabel=New-ModGuiLabel 'Ready';$script:guiActivePage='Cheats';$script:guiJob=$null
    foreach($control in @($script:guiSessionCard,$script:guiInlineHost)){$form.Controls.Add($control)}
    [void]$form.Handle
    . (Join-Path $PSScriptRoot 'LauncherAsk.ps1')
    Assert-GuiTest ($null -ne ('TaeAskFilter' -as [type])) 'The question focus helper did not compile on this Windows PowerShell.'
    foreach($case in @(@('Yes',$true),@('No',$false))){
        $script:wanted=$case[0];$timer=New-Object System.Windows.Forms.Timer;$timer.Interval=50
        $timer.Add_Tick({$button=@($script:guiAskButtons | Where-Object {$_.Text -ceq $script:wanted});if($null -ne $script:guiAsk -and $button.Count -eq 1){Submit-ModAsk ([string]$button[0].Tag)}})
        $timer.Start();$answer=Confirm-ModAsk 'Set the money to $0?' 'Cheats';$timer.Stop();$timer.Dispose()
        Assert-GuiTest ($answer -eq $case[1] -and $null -eq $script:guiAsk -and $null -eq $script:guiAskFilter) ('The question panel returned the wrong answer for '+$case[0])
    }
    $reply=Join-Path $script:guiAskDir 'answer-test.txt'
    foreach($case in @(@('List',1,'#pick','b'),@('Batch',0,'#checked','1,2'))){
        $rows=@([pscustomobject]@{key='a';label='First';help='Help a'},[pscustomobject]@{key='b';label='Second';help='Help b'})
        [IO.File]::WriteAllText((Join-Path $script:guiAskDir 'ask-test.json'),(ConvertTo-Json -Depth 5 -InputObject ([pscustomobject]@{kind=$case[0];page='Example';prompt='Pick';notes='Notes';default='0';rows=$rows;action='Add';max=2;all=$true;reply=$reply})))
        $script:guiJob=[pscustomobject]@{};$script:guiActivePage='Custom';Sync-ModAsk
        Assert-GuiTest ($null -ne $script:guiAsk -and $script:guiAskPanel.Width -gt 700) 'A question from an action was not shown over the editor.'
        if($case[0] -eq 'List'){$script:guiAskList.SelectedIndex=$case[1];Assert-GuiTest ($script:guiAskHelp.Text -ceq 'Help b' -and $script:guiAskButtons[0].Enabled) 'The list did not react to a choice.'}
        else{Submit-ModAsk '#checked';Assert-GuiTest ($null -ne $script:guiAsk) 'An empty checklist was accepted.';Submit-ModAsk '#all'}
        Submit-ModAsk $case[2]
        Assert-GuiTest ([IO.File]::ReadAllText($reply) -ceq $case[3]) ('The answer to a '+$case[0]+' question was wrong.')
        [IO.File]::Delete($reply)
    }
    $script:guiJob=$null;Show-ModNotice 'Example message' 'Example'
    Assert-GuiTest ($script:guiAsk.kind -eq 'Notice' -and $null -eq $script:guiAskFilter) 'A message blocked the launcher.'
    Submit-ModAsk 'OK'
    # What's New stays until it is dismissed, and only then is it remembered.
    $script:ModVersion='9.9.9';$script:guiNewsSeen=Join-Path $script:guiAskDir 'seen.txt'
    [void](Open-ModAsk ([pscustomobject]@{kind='Notice';page='New';prompt='New';notes='v9.9.9';default='';reply='';news=$true}))
    Assert-GuiTest ($script:guiAskButtons[0].Text -ceq 'Dismiss' -and !(Test-Path -LiteralPath $script:guiNewsSeen)) 'The change list was not shown.'
    Submit-ModAsk ([string]$script:guiAskButtons[0].Tag)
    Assert-GuiTest ($null -eq $script:guiAsk -and [IO.File]::ReadAllText($script:guiNewsSeen) -ceq '9.9.9') 'Dismiss was not remembered.'
    # The display choice changes only the two display settings.
    . (Join-Path $PSScriptRoot 'WindowedStartup.ps1')
    foreach($pair in @(@('{"a":true,"fullscreen":false,"fullscreenBorderless":false}','{"a":true,"fullscreen":true,"fullscreenBorderless":true}'),@('{"a":1.0,"fullscreen":0.0,"fullscreenBorderless":0.0}','{"a":1.0,"fullscreen":1.0,"fullscreenBorderless":1.0}'))){
        $on=Set-WindowedField (Set-WindowedField $pair[0] 'fullscreen' $true $true) 'fullscreenBorderless' $true $true
        Assert-GuiTest ($on -ceq $pair[1] -and (Set-WindowedField (Set-WindowedField $on 'fullscreen' $true) 'fullscreenBorderless' $false) -ceq $pair[0]) 'The display choice was saved wrongly.'
    }
    Remove-ModAskFolder
    Assert-GuiTest (!(Test-Path -LiteralPath $script:guiAskDir)) 'The question folder was left behind.'
}finally{$form.Dispose();Remove-Item Env:\TAE_ROSTER_ASK,Env:\TAE_ROSTER_ASK_PID -ErrorAction SilentlyContinue}
if($TestInline){
    # Synthetic, no-game fixture. The private module must mount and return
    # without opening a top-level Form, launching a child process, or exiting.
    $fixture=Join-Path ([IO.Path]::GetTempPath()) ('BruiserInlineTest-'+[Guid]::NewGuid().ToString('N'))
    $owner=New-Object System.Windows.Forms.Form
    $panel=New-Object System.Windows.Forms.Panel;$panel.Dock='Fill';$owner.Controls.Add($panel)
    $state=[pscustomobject]@{savedRevision=0;lastName='';lastFile=''}
    $module=$null
    try{
        [void](New-Item -ItemType Directory -Path (Join-Path $fixture 'mods\Taes Enhanced Roster\CustomBoxers') -Force)
        $module=Import-Module -Name (Join-Path $PSScriptRoot 'BoxerCreatorInline.psm1') -ArgumentList @($fixture,$panel,$owner,$state) -Force -PassThru
        Assert-GuiTest ($panel.Controls.Count -eq 1 -and $panel.Controls[0] -is [System.Windows.Forms.UserControl]) 'Inline creator failed to mount a UserControl.'
        Assert-GuiTest ([bool](& $module {Open-ModInlineCreatorProfile 'New' $null})) 'Inline New Boxer failed.'
        Assert-GuiTest (![bool](& $module {Test-ModInlineCreatorDirty})) 'New template was marked dirty.'
        Assert-GuiTest ($state.savedRevision -eq 0) 'Mounting wrote a profile.'
    }finally{
        if($null -ne $module){& $module {Close-ModInlineCreator};Remove-Module -ModuleInfo $module -Force}
        $owner.Dispose()
        if(Test-Path -LiteralPath $fixture){Remove-Item -LiteralPath $fixture -Recurse -Force}
    }
    Microsoft.PowerShell.Utility\Write-Host 'PASS: inline creator mounted and returned without a new editor window.' -ForegroundColor Green
}
Microsoft.PowerShell.Utility\Write-Host 'PASS: parses all scripts, quotes child arguments, maps original choices and passes questions to the launcher and back.' -ForegroundColor Green
