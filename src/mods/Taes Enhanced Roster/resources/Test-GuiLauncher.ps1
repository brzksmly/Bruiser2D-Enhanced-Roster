# This synthetic fixture never accesses game files or changes a roster.
# Run in Windows PowerShell 5.1 with -NoProfile -STA.
param([switch]$ShowSample,[switch]$TestInline)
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
# Build only synthetic dialog data (not a running launcher session).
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
if($ShowSample){
    Add-ModGuiNote 'This prompt does not modify any files. Choose Yes or No.'
    $choice=Show-ModGuiChoice 'Synthetic confirmation?' @('Y','N') 'N'
    Assert-GuiTest ($choice -in @('Y','N')) 'Invalid selection.'
    Set-ModGuiPage 'Synthetic batch'
    $answer=Show-ModGuiBatch @([pscustomobject]@{name='Example 1';file='a.json'},[pscustomobject]@{name='Example 2';file='b.json'}) 'Add' 2 $true
    Assert-GuiTest ($answer -match '^(0|[12](,[12])?)$') 'Invalid batch selection.'
}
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
Microsoft.PowerShell.Utility\Write-Host 'PASS: parses all scripts, quotes child arguments, maps original choices and tests optional visual dialogs.' -ForegroundColor Green
