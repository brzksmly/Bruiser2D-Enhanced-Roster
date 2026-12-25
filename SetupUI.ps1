# Shared presentation and locations for all setup actions.
$script:ModRoot=Split-Path -Parent $PSScriptRoot
$script:ModName="Taes Enhanced Roster"
. (Join-Path $PSScriptRoot 'MigrationCore.ps1')
. (Join-Path $PSScriptRoot 'ActionLock.ps1')
function Assert-ModFolderMigration([string]$GameRoot){
    $legacy=Join-Path $GameRoot 'mods\TaeRosterMod'
    $marker=Join-Path $GameRoot 'mods\Taes Enhanced Roster\update-transaction.json'
    if(Test-Path -LiteralPath $marker){throw 'A launcher update was interrupted. Do not delete update-transaction.json. See README.txt for recovery.'}
    if(!(Test-Path -LiteralPath $legacy)){return}
    if(!(Get-Command Get-BruisersProcesses -ErrorAction SilentlyContinue)){throw 'Close the game and reopen Enhanced Roster.bat to migrate the old folder.'}
    $migrationForm=$null
    try{
        if($script:ModGuiEnabled -or (Get-Command Trace-ModGuiStartup -ErrorAction SilentlyContinue)){
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $migrationForm=New-Object System.Windows.Forms.Form
            $migrationForm.Text='Bruiser Enhanced - Preserving your mod data'
            $migrationForm.Size=[System.Drawing.Size]::new(500,155)
            $migrationForm.StartPosition='CenterScreen';$migrationForm.ControlBox=$false
            $migrationForm.FormBorderStyle='FixedDialog'
            $migrationLabel=New-Object System.Windows.Forms.Label
            $migrationLabel.Location=[System.Drawing.Point]::new(16,16);$migrationLabel.Size=[System.Drawing.Size]::new(454,88)
            $migrationLabel.Text='Migrating the older mod folder. Custom boxers and recovery files will be verified before the original folder is archived. Please wait.'
            $migrationForm.Controls.Add($migrationLabel);$migrationForm.Show();$migrationForm.Refresh()
            [System.Windows.Forms.Application]::DoEvents()
        }else{Microsoft.PowerShell.Utility\Write-Host 'Migrating the older mod folder. Please wait...'}
        $result=Invoke-ModExclusiveAction {
        # Verify no older launcher process is actively using the legacy folder.
        $legacyPath=[IO.Path]::GetFullPath($legacy)
        foreach($process in @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe' OR Name='cmd.exe'" -ErrorAction Stop)){
            if($process.ProcessId -ne $PID -and $process.CommandLine -and $process.CommandLine.IndexOf($legacyPath,[StringComparison]::OrdinalIgnoreCase) -ge 0){throw 'Close the older TaeRosterMod launcher and reopen this launcher to migrate.'}
        }
        Invoke-ModLegacyMigration $GameRoot {
            if(@(Get-BruisersProcesses $GameRoot).Count -ne 0){throw 'Close Bruisers normally before the one-time folder migration. No existing profiles or backups were overwritten.'}
        }
        }
    }finally{if($null -ne $migrationForm){$migrationForm.Close();$migrationForm.Dispose()}}
    if($null -ne $result){
        $message="Folder migration completed. Copied $($result.copied) missing data files. The complete old folder is preserved at: $($result.archive)"
        if(@($result.conflicts).Count -gt 0){$message+=". Existing same-name files were kept; old copies are in the archive ($(@($result.conflicts).Count) conflict(s))."}
        Write-ModLog $message
        if($script:ModGuiEnabled -or (Get-Command Trace-ModGuiStartup -ErrorAction SilentlyContinue)){
            Add-Type -AssemblyName System.Windows.Forms
            [void][System.Windows.Forms.MessageBox]::Show($message,'Bruiser Enhanced - Migration completed','OK','Information')
        }else{Microsoft.PowerShell.Utility\Write-Host $message}
    }
}
$script:SetupName="Bruisers 2D Boxing Enhanced | $script:ModName"
$script:HeaderShown=$false
$script:ModVersion=([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'mod-version.txt'))).Trim()
if($script:ModVersion -notmatch '^\d+\.\d+\.\d+$'){throw 'Invalid mod version. Re-extract the full release ZIP.'}
try{$Host.UI.RawUI.WindowTitle="$script:SetupName v$script:ModVersion"}catch{}
. (Join-Path $PSScriptRoot 'SessionLog.ps1')
Join-ModSessionLog
$script:ModGuiEnabled=($env:TAE_ROSTER_GUI -eq '1')
if($script:ModGuiEnabled){. (Join-Path $PSScriptRoot 'GuiDialogs.ps1')}
function Show-Page([string]$Title,[ConsoleColor]$Color=[ConsoleColor]::Cyan){
    if($script:ModGuiEnabled){Set-ModGuiPage $Title;Write-ModLog ("Page: "+$Title);return}
    Write-Host ''
    if(!$script:HeaderShown){
        Write-Host "$script:SetupName v$script:ModVersion" -ForegroundColor Cyan
        $script:HeaderShown=$true
    }
    Write-Host ('-' * 62) -ForegroundColor DarkGray
    Write-Host $Title -ForegroundColor $Color
    Write-ModLog ("Page: "+$Title)
    Write-Host ''
}
function Show-Option([string]$Key,[string]$Label,[string]$HelpText='',[ConsoleColor]$KeyColor=[ConsoleColor]::Cyan){
    if($script:ModGuiEnabled){Add-ModGuiOption $Key $Label $HelpText;return}
    Write-Host ("  [{0}]" -f $Key) -NoNewline -ForegroundColor $KeyColor
    Write-Host ("  "+$Label) -ForegroundColor White
    if($HelpText){Write-Host ("       "+$HelpText) -ForegroundColor Gray}
}
function Show-Note([string]$Message){if($script:ModGuiEnabled){Add-ModGuiNote $Message}else{Write-Host ("  "+$Message) -ForegroundColor Gray};Write-ModLog $Message}
function Show-OK([string]$Message){if($script:ModGuiEnabled){Add-ModGuiNote ("OK: "+$Message)}else{Write-Host ("  [OK] "+$Message) -ForegroundColor Green};Write-ModLog $Message 'OK'}
function Read-Choice([string]$Prompt,[string[]]$Allowed,[string]$Default){
    if($script:ModGuiEnabled){
        $answer=Show-ModGuiChoice $Prompt $Allowed $Default
        if($answer -notin $Allowed){throw 'GUI returned an invalid choice. Action stopped.'}
        Write-ModLog ("Choice: "+$answer+" | "+$Prompt)
        return $answer
    }
    Write-Host ''
    do{
        $answer=(Read-Host ("  "+$Prompt)).Trim()
        if($answer -eq ''){$answer=$Default}
        if($answer -notin $Allowed){Write-Host ('  Please choose '+($Allowed -join ' / ')+'.') -ForegroundColor Yellow}
    }until($answer -in $Allowed)
    Write-ModLog ("Choice: "+$answer+" | "+$Prompt)
    return $answer
}
