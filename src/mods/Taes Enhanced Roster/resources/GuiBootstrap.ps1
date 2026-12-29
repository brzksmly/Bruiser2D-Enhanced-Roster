# Direct Windows PowerShell startup path; does not read or write game data.
param([switch]$KeepConsole)
$ErrorActionPreference='Stop'
$env:TAE_ROSTER_GUI_STARTUP_LOG=''
$env:TAE_ROSTER_KEEP_CONSOLE=if($KeepConsole){'1'}else{'0'}
$dir=Join-Path (Split-Path -Parent $PSScriptRoot) 'logs'
foreach($candidate in @((Join-Path $dir 'GUI-startup.log'),(Join-Path ([IO.Path]::GetTempPath()) 'Bruisers-GUI-startup.log'))){
    try{
        [void](New-Item -ItemType Directory -Path (Split-Path -Parent $candidate) -Force)
        [IO.File]::WriteAllText($candidate,'Tae''s Enhanced Bruiser2D GUI startup'+[Environment]::NewLine,[System.Text.UTF8Encoding]::new($false))
        $env:TAE_ROSTER_GUI_STARTUP_LOG=$candidate;break
    }catch{}
}
function Trace-ModGuiStartup([string]$Message){
    $line=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff')+'  '+$Message
    if($env:TAE_ROSTER_GUI_STARTUP_LOG){try{[IO.File]::AppendAllText($env:TAE_ROSTER_GUI_STARTUP_LOG,$line+[Environment]::NewLine,[System.Text.UTF8Encoding]::new($false))}catch{}}
    if($env:TAE_ROSTER_KEEP_CONSOLE -eq '1'){Microsoft.PowerShell.Utility\Write-Host $line}
}
function Hide-ModGuiConsole {
    if($env:TAE_ROSTER_KEEP_CONSOLE -eq '1'){return}
    try{
        if(!('TaeRosterGuiConsole' -as [type])){
            Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class TaeRosterGuiConsole { [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow); }'
        }
        $handle=[TaeRosterGuiConsole]::GetConsoleWindow()
        if($handle -ne [IntPtr]::Zero){[void][TaeRosterGuiConsole]::ShowWindowAsync($handle,0)}
    }catch{Trace-ModGuiStartup ('Console hide unavailable: '+$_.Exception.Message)}
}
$guiMutex=$null;$guiOwned=$false
try{
    Add-Type -AssemblyName System.Windows.Forms
    $guiMutex=[System.Threading.Mutex]::new($false,'Local\BruiserEnhancedRosterDashboard')
    try{$guiOwned=$guiMutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$guiOwned=$true}
    if(!$guiOwned){[void][System.Windows.Forms.MessageBox]::Show('Tae''s Enhanced Bruiser2D is already open. Return to the existing launcher window.','Tae''s Enhanced Bruiser2D','OK','Information');exit 0}
    Trace-ModGuiStartup ('PowerShell '+$PSVersionTable.PSVersion+' | thread '+[System.Threading.Thread]::CurrentThread.GetApartmentState())
    if([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA){throw 'The GUI requires STA mode. Open Enhanced Roster.bat.'}
    $transaction=Join-Path (Split-Path -Parent $PSScriptRoot) 'update-transaction.json'
    if(Test-Path -LiteralPath $transaction){throw ('An update was interrupted. Do not delete the transaction marker. See README.txt and the Taes Enhanced Roster Recovery folder. Marker: '+$transaction)}
    $required=@('MigrationCore.ps1','UpdateInstallCore.ps1','UpdateInstaller.ps1','GuiLauncher.ps1','GuiTheme.ps1','GuiProcess.ps1','GuiDialogs.ps1','SetupUI.ps1','SessionLog.ps1','GameControl.ps1','WindowedStartup.ps1','BoxerFolder.ps1','StarterBoxers.ps1','BoxerCreatorCore.ps1','BoxerCreatorCmd.ps1','BoxerCreator.ps1','BoxerCreatorInline.psm1','FolderOwnership.ps1','CheatCore.ps1','CareerTools.ps1','FightWatch.ps1','CheatsTab.ps1','LauncherAsk.ps1','GameBackup.ps1','HolidayCore.ps1','HolidayTab.ps1','HolidayPatch.cs','HolidayPack.txt','Cheats.ps1','Launcher.ps1','ActionLock.ps1','RosterMod.ps1','CustomRoster.ps1','CareerMod.ps1','CareerUndo.ps1','RosterRecovery.ps1','FolderLaunchReceipt.ps1','ExperimentalReload.ps1','RepairRoster.ps1','AdaptivePatch.cs','creator-template.json','creator-guide.json','known-build.json','UpdateCore.ps1','UpdateCheck.ps1','update-config.json','roster-names.json','Tae_Real_Boxers_60.json','career-roster-default.json','elite-fighters.json','career-identities.json','mod-version.txt')
    foreach($name in $required){
        $file=Join-Path $PSScriptRoot $name
        if(!(Test-Path -LiteralPath $file -PathType Leaf)){throw "Missing resources\$name. Extract the complete update."}
        if([IO.Path]::GetExtension($name) -in @('.ps1','.psm1')){
            $tokens=$null;$parseErrors=$null
            [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$parseErrors)
            if(@($parseErrors).Count -gt 0){throw ('Syntax error in '+$name+': '+($parseErrors -join '; '))}
        }elseif([IO.Path]::GetExtension($name) -eq '.json'){
            try{[void](ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file)))}catch{throw ('Invalid JSON in '+$name+': '+$_.Exception.Message)}
        }
    }
    Trace-ModGuiStartup 'Required files and PowerShell syntax checked'
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    Trace-ModGuiStartup 'Windows Forms loaded'
    & (Join-Path $PSScriptRoot 'GuiLauncher.ps1')
    Trace-ModGuiStartup 'Launcher exited normally'
    exit 0
}catch{
    $message=$_.Exception.Message
    $detail=$message+[Environment]::NewLine+$_.InvocationInfo.PositionMessage+[Environment]::NewLine+$_.ScriptStackTrace
    Trace-ModGuiStartup ('ERROR: '+$detail)
    Microsoft.PowerShell.Utility\Write-Host $detail -ForegroundColor Red
    try{
        Add-Type -AssemblyName System.Windows.Forms
        $info=(@('The visual launcher could not start.','',$message,'',('Startup log: '+$env:TAE_ROSTER_GUI_STARTUP_LOG),'','Use resources\Launch Enhanced Roster GUI - Troubleshoot.bat if needed.') -join [Environment]::NewLine)
        [void][System.Windows.Forms.MessageBox]::Show($info,'Tae''s Enhanced Bruiser2D - GUI startup',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error)
    }catch{}
    exit 1
}
finally{
    if($guiOwned -and $null -ne $guiMutex){$guiMutex.ReleaseMutex()}
    if($null -ne $guiMutex){$guiMutex.Dispose()}
}
