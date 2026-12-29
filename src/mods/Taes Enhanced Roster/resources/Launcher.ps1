param([ValidateSet('1','2','3','4','5','6','7','9','10','11','12','13','14','15','16')][string]$GuiAction,[string]$SelectedGameRoot)
if($GuiAction){$env:TAE_ROSTER_GUI='1'}else{Remove-Item Env:\TAE_ROSTER_GUI -ErrorAction SilentlyContinue}
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'GameControl.ps1')
. (Join-Path $PSScriptRoot 'RosterRecovery.ps1')
. (Join-Path $PSScriptRoot 'FolderLaunchReceipt.ps1')
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
. (Join-Path $PSScriptRoot 'GameBackup.ps1')
. (Join-Path $PSScriptRoot 'HolidayCore.ps1')
. (Join-Path $PSScriptRoot 'CareerTools.ps1')
. (Join-Path $PSScriptRoot 'ActionLock.ps1')
. (Join-Path $PSScriptRoot 'StarterBoxers.ps1')
if(!$GuiAction -or !$script:ModLogPath){Start-ModSessionLog}
if($GuiAction -and $SelectedGameRoot -and (Test-Path -LiteralPath (Join-Path $SelectedGameRoot 'data.win') -PathType Leaf)){$script:LauncherGameRoot=[IO.Path]::GetFullPath($SelectedGameRoot)}
function Move-LegacySetupFiles {
    # Move exact prior distribution files to a single archive directory.
    # Never touch unrecognized files, altered scripts, settings or saves.
    $legacyPath=Join-Path $PSScriptRoot 'legacy-files.json'
    if(!(Test-Path -LiteralPath $legacyPath -PathType Leaf)){return}
    $manifest=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($legacyPath))
    $archive=Join-Path $script:ModRoot 'backups\legacy-setup'
    $moved=0
    foreach($prop in $manifest.PSObject.Properties){
        $name=[string]$prop.Name
        if([IO.Path]::GetFileName($name) -cne $name -or $name -ieq 'Install Enhanced Roster.bat'){continue}
        $path=Join-Path $script:ModRoot $name
        if(!(Test-Path -LiteralPath $path -PathType Leaf)){continue}
        try{
            $hash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant()
            if(@($prop.Value) -notcontains $hash){continue}
            [void](New-Item -ItemType Directory -Path $archive -Force)
            $dest=Join-Path $archive ($hash.Substring(0,12)+'-'+$name)
            if(Test-Path -LiteralPath $dest){$dest=Join-Path $archive ([Guid]::NewGuid().ToString('N')+'-'+$name)}
            [IO.File]::Move($path,$dest)
            $moved++
        }catch{Write-ModWarning "Could not archive $name. It was left in place."}
    }
    if($moved -gt 0){Show-OK "Archived $moved old setup files. Backups and saves were preserved."}
}
$windowsPowerShell=Join-Path $PSHOME 'powershell.exe'
function Run-SetupScript([string]$Name,[string[]]$Arguments=@()){
    $target=Join-Path $PSScriptRoot $Name
    if(!(Test-Path -LiteralPath $target -PathType Leaf)){throw "Missing $Name. Re-extract the complete release ZIP."}
    $mode=''
    for($i=0;$i -lt ($Arguments.Count-1);$i++){if($Arguments[$i] -eq '-Mode'){$mode=$Arguments[$i+1];break}}
    Write-ModLog "Starting setup script: $Name; mode: $mode."
    if($script:ModGuiEnabled){$script:ChildExitCode=Invoke-ModHiddenScript $target $Arguments}
    else{& $windowsPowerShell -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File $target @Arguments;$script:ChildExitCode=[int]$LASTEXITCODE}
    Write-ModLog "Setup script finished: $Name; mode: $mode; exit code $script:ChildExitCode."
}
# These replace data.win, so paused ages are turned off for the change and back on afterward.
function Run-RosterModKeepingAges([string]$Mode,[string]$GameRoot){
    $paused=@(Get-ModPausedAges $GameRoot)
    Run-SetupScript 'RosterMod.ps1' @('-Mode',$Mode,'-InstallRoot',$GameRoot)
    if($paused.Count -gt 0){Restore-ModPausedAges $GameRoot $paused}
}
function Show-Uninstall([string]$GameRoot) {
    Show-Page 'Revert Or Uninstall'
    Show-Note 'Close Bruisers before restoring anything. Backups will be kept.'
    Show-Option '1' 'Revert To Default Roster / Uninstall Game Roster' 'Restore original game data, developer menu label and pre-install saved roster; keep career saves.'
    Show-Option '2' 'Uninstall Career Roster' 'Restore a selected unchanged enhanced career to its pre-mod state.'
    Show-Option '3' 'Uninstall Both' 'Restore an eligible career first, then the original game files.'
    Show-Option '0' 'Cancel'
    $action=Read-Choice 'Choose 1, 2, 3 or 0 (Enter = cancel)' @('1','2','3','0') '0'
    if($action -eq '0'){Show-Note 'Nothing changed.';return}
    if($action -eq '3'){
        $both=Read-Choice 'Uninstall both if the selected career can be restored? (Y/N, Enter = N)' @('Y','N') 'N'
        if($both -ne 'Y'){return}
    }
    if($action -eq '1'){
        $confirm=Read-Choice 'Restore original game roster? (Y/N, Enter = N)' @('Y','N') 'N'
        if($confirm -ne 'Y'){Show-Note 'Game roster unchanged.';return}
    }
    if(!(Close-Bruisers $GameRoot)){return}
    if($action -in @('2','3')){
        Run-SetupScript 'CareerUndo.ps1'
        if($script:ChildExitCode -ne 0){
            if($action -eq '3' -and $script:ChildExitCode -eq 2){
                Show-Note 'No unchanged career can be restored. Preserving all career progress and continuing with the game roster restore.'
            }else{
                if($action -eq '3'){Show-Note 'Both-component uninstall stopped. Game roster unchanged; choose option 1 separately if desired.'}
                return
            }
        }
    }
    if($action -in @('1','3')){
        Show-Note 'The current saved roster is backed up before restore; unrelated settings remain unchanged.'
        Run-SetupScript 'RosterMod.ps1' @('-Mode','Restore','-InstallRoot',$GameRoot)
        if($script:ChildExitCode -ne 0){Write-ModWarning 'Default game roster could not be fully restored. See the message above.'}
        elseif($action -eq '3'){Show-OK 'Game roster restored. Career outcome is shown above; backups retained.'}
    }
}
function Invoke-RosterInstall([string]$GameRoot){
    # Keep the child console directly attached for interactive prompts.
    # Report success through a variable rather than capturing child output.
    $script:InstallSucceeded=$false
    if(!(Close-Bruisers $GameRoot)){return}
    Show-Note 'Selected: Install / update roster mod.'
    try{Move-LegacySetupFiles}catch{Write-ModWarning 'Old setup file cleanup was skipped. Mod setup remains available.'}
    Run-RosterModKeepingAges 'Install' $GameRoot
    $script:InstallSucceeded=($script:ChildExitCode -eq 0)
}
function Invoke-FolderLoad([string]$GameRoot,[switch]$VerifyForLaunch){
    # Option 3 and the first stage of option 4 use exactly this path.
    # Do not capture child console output in a Boolean expression.
    $script:FolderLoadSucceeded=$false
    $script:FolderReceipt=$null
    if(!(Close-Bruisers $GameRoot)){return}
    $backupDir=Join-Path (Join-Path $GameRoot 'mods\Taes Enhanced Roster') 'backups'
    [void](New-Item -ItemType Directory -Path $backupDir -Force)
    $receiptPath=$null
    $loadArgs=@('-Mode','LoadBoxers','-InstallRoot',$GameRoot)
    if($VerifyForLaunch){
        $receiptPath=Join-Path $backupDir ('folder-launch-'+[Guid]::NewGuid().ToString('N')+'.json')
        $loadArgs+=@('-LoadReceiptPath',$receiptPath)
    }
    try{
        if($VerifyForLaunch){Show-Page 'Step 1 Of 2: Load CustomBoxers'}else{Show-Page 'Load CustomBoxers'}
        Run-SetupScript 'RosterMod.ps1' $loadArgs
        if($script:ChildExitCode -eq 3){
            Show-Note 'New installation or game patch update needed before loading boxers.'
            $install=Read-Choice 'Run the regular roster installation now? (Y/N, Enter = N)' @('Y','N') 'N'
            if($install -ne 'Y'){return}
            Invoke-RosterInstall $GameRoot
            if(!$script:InstallSucceeded){return}
            if(!(Close-Bruisers $GameRoot)){return}
            Run-SetupScript 'RosterMod.ps1' $loadArgs
        }
        if($script:ChildExitCode -ne 0){
            Show-Note "Folder loading did not complete (exit $script:ChildExitCode). No automatic start."
            return
        }
        if(!$VerifyForLaunch){$script:FolderLoadSucceeded=$true;Show-OK 'Folder loading complete.';return}
        if(!(Test-Path -LiteralPath $receiptPath -PathType Leaf)){
            Write-ModWarning 'The loader returned success but no roster receipt. Re-extract the full update; use option 5 manually if needed.'
            return
        }
        $receipt=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($receiptPath))
        Assert-FolderLaunchReceipt $receipt
        $script:FolderReceipt=$receipt
        $script:FolderLoadSucceeded=$true
        Show-OK "Folder loading complete. $($receipt.count) saved Custom fighters verified."
    }finally{
        if($receiptPath -and (Test-Path -LiteralPath $receiptPath -PathType Leaf)){Remove-Item -LiteralPath $receiptPath -Force -ErrorAction SilentlyContinue}
    }
}
function Invoke-FolderLoadAndLaunch([string]$GameRoot){
    Write-ModLog 'Option 4: starting option-3 load stage.'
    Invoke-FolderLoad $GameRoot -VerifyForLaunch
    if(!$script:FolderLoadSucceeded){Write-ModLog 'Option 4: load stage did not complete; no launch.' 'WARN';return}
    try{
        if(!(Wait-FolderLaunchReady $GameRoot $script:FolderReceipt)){return}
    }catch{
        Write-ModWarning ('Option 4: saved roster verification stopped: '+$_.Exception.Message)
        Show-Note 'Wait for Steam Cloud to settle, then use options 3 and 5. Send the troubleshooting log if needed.'
        return
    }
    Write-ModLog 'Option 4: roster stable; starting the option-5 restart action.'
    # Use the exact option-5 action, including its process check, rather
    # than launching directly from within the load stage.
    if(!(Restart-Bruisers $GameRoot ([string]$script:FolderReceipt.target))){
        Show-Note 'Roster load succeeded. Wait for Steam and choose option 5 when ready.'
        return
    }
    Start-Sleep -Seconds 2
    try{
        Assert-FolderLaunchReceipt $script:FolderReceipt
        Show-OK 'Saved roster still matches after the game process started.'
    }catch{
        Write-ModWarning ('Saved roster changed during launch: '+$_.Exception.Message)
        Show-Note 'Possible game or Steam Cloud overwrite. Use options 3 then 5 and send the log.'
    }
    Show-Note 'Game process confirmed. Check Quick Play > Custom; only the saved roster has been verified.'
}
function Invoke-LauncherAction([string]$choice){
    if($script:ModGuiEnabled){
        $pageTitle=switch($choice){'1'{'Install or update roster'} '2'{'Revert or uninstall'} '3'{'Load CustomBoxers'} '4'{'Load and start'} '5'{'Start or restart game'} '6'{'Close game'} '7'{'Hot Reload (Experimental)'} '9'{'Boxer creator'} '10'{'Career roster'} '11'{'Custom career roster'} '12'{'Early amateur fight'} '13'{'Repair exported roster'} '14'{'Restore original career'} '15'{'Install Holiday Pack'} '16'{'Remove Holiday Pack'} default{'Setup'}}
        Show-Page $pageTitle
    }
    if($choice -eq '13'){Run-SetupScript 'RepairRoster.ps1';return}
    $gameRoot=Resolve-LauncherGameRoot
    if(!$gameRoot){Show-Note 'Game selection cancelled.';return}
    if(!$GuiAction){Initialize-ModStarterBoxersForGame $gameRoot}
    switch($choice){
        '1'{
            Invoke-RosterInstall $gameRoot
            if($script:InstallSucceeded){
                Show-OK 'Roster setup finished.'
                Show-Option '1' 'Return To Launcher'
                Show-Option '2' 'Start Bruisers'
                $finish=Read-Choice 'Choose 1 or 2 (Enter = launcher)' @('1','2') '1'
                if($finish -eq '2'){[void](Start-Bruisers $gameRoot)}
            }
        }
        '2'{
            try{Move-LegacySetupFiles}catch{Write-ModWarning 'Old setup cleanup skipped.'}
            Show-Uninstall $gameRoot
        }
        '3'{Invoke-FolderLoad $gameRoot;if($script:FolderLoadSucceeded){Show-Note 'Choose option 5 when ready to start Bruisers.'}}
        '4'{Invoke-FolderLoadAndLaunch $gameRoot}
        '5'{[void](Restart-Bruisers $gameRoot)}
        '9'{
            if($script:ModGuiEnabled){Run-SetupScript 'BoxerCreator.ps1' @('-InstallRoot',$gameRoot)}
            else{Run-SetupScript 'BoxerCreatorCmd.ps1' @('-InstallRoot',$gameRoot)}
            if($script:ChildExitCode -eq 0){
                Show-OK 'Creator saved profile(s) directly into CustomBoxers.'
                Show-Note 'New fighters can use experimental hot reload; existing fighter edits require a normal load.'
                Show-Option '1' 'Update Folder Only (Game Closes Normally)'
                Show-Option '2' 'Update Folder And Start / Restart'
                Show-Option '3' 'Hot Reload (Experimental) - New Fighters Only'
                Show-Option '0' 'Return To Launcher (Folder Files Already Saved)'
                $next=Read-Choice 'Choose 1, 2, 3 or 0 (Enter = return)' @('1','2','3','0') '0'
                switch($next){
                    '1'{Invoke-LauncherAction '3'}
                    '2'{Invoke-LauncherAction '4'}
                    '3'{Invoke-LauncherAction '7'}
                }
            }elseif($script:ChildExitCode -eq 2){Show-Note 'Creator closed without saving.'}
            else{Write-ModWarning 'Creator could not complete; check the log.'}
        }
        '7'{Run-SetupScript 'RosterMod.ps1' @('-Mode','HotLoadBoxers','-InstallRoot',$gameRoot)}
        '6'{[void](Close-Bruisers $gameRoot)}
        '10'{if(Close-Bruisers $gameRoot){Run-SetupScript 'CareerMod.ps1' @('-GameRoot',$gameRoot)}}
        '11'{if(Close-Bruisers $gameRoot){Run-SetupScript 'CareerMod.ps1' @('-GameRoot',$gameRoot,'-UseCustomRoster')}}
        '12'{if(Close-Bruisers $gameRoot){Run-SetupScript 'CareerMod.ps1' @('-GameRoot',$gameRoot,'-EarlyAmateurRefresh')}}
        '14'{if(Close-Bruisers $gameRoot){Run-SetupScript 'CareerUndo.ps1'}}
        '15'{if(Close-Bruisers $gameRoot){Run-RosterModKeepingAges 'InstallPack' $gameRoot}}
        '16'{if(Close-Bruisers $gameRoot){Run-RosterModKeepingAges 'RemovePack' $gameRoot}}
    }
}
if($GuiAction){
    try{Write-ModLog ("Visual launcher action: "+$GuiAction);Invoke-ModExclusiveAction {Invoke-LauncherAction $GuiAction};if($GuiAction -in @('15','16') -and $script:ChildExitCode){exit $script:ChildExitCode};exit 0}
    catch{Write-ModWarning ('Launcher action stopped: '+$_.Exception.Message);exit 1}
}
try{
    Show-Page 'Welcome To Tae''s Enhanced Bruiser2D'
    $localRoot=[IO.Path]::GetFullPath((Join-Path $script:ModRoot '..\..'))
    if(Test-Path -LiteralPath (Join-Path $localRoot 'data.win') -PathType Leaf){
        try{Assert-ModFolderMigration $localRoot;Sync-ModMenuVersion $localRoot;Move-ModOldBackup $localRoot;Repair-ModGameEdits $localRoot;Sync-ModPackSkin $localRoot;Initialize-ModStarterBoxersForGame $localRoot}catch{Write-ModWarning ('Startup migration or starter setup deferred: '+$_.Exception.Message)}
    }
    Show-Note '116 existing fighter name labels updated to real-boxer counterparts.'
    Show-Note '60 initial custom presets plus Jake Paul (Created) and Kimbo Slice (Created) in CustomBoxers.'
    Show-Note 'Optional balanced Career Mode rosters and versioned menu label where supported.'
    Show-Note 'Original files and saved rosters are backed up. Game closes normally, never forcibly.'
    if($script:ModLogPath){Show-Note ('Troubleshooting log: logs\'+[IO.Path]::GetFileName($script:ModLogPath))}
    while($true){
        Show-Page 'Main Menu'
        $statusRoot=$script:LauncherGameRoot
        if(!$statusRoot){$statusRoot=[IO.Path]::GetFullPath((Join-Path $script:ModRoot '..\..'))}
        if(Test-Path -LiteralPath (Join-Path $statusRoot 'data.win') -PathType Leaf){
            try{
                if(@(Get-BruisersProcesses $statusRoot).Count -gt 0){Show-Note 'Game status: running'}
                else{Show-Note 'Game status: closed'}
            }catch{Show-Note 'Game status: not verified'}
        }else{Show-Note 'Game folder will be selected when you choose an action.'}
        Show-Option '1' 'Install / Update Enhanced Roster' 'Install the game roster enhancement and optional Career Mode setup.'
        Write-Host ''
        Show-Option '2' 'Revert To Default Roster / Uninstall' 'Restore backed-up game files, roster and optional career changes.'
        Write-Host ''
        Show-Option '0' 'Exit Launcher' 'Closes the launcher only; leaves Bruisers running.'
        Show-Option '8' 'Open Troubleshooting Log' 'View this session log for troubleshooting.'
        Show-Page 'CustomBoxers' -Color Yellow
        Show-Option '3' 'Load CustomBoxers Folder' 'Match Custom to the folder: add new profiles, delete boxers not in it (built-in 60 stay). Game stays closed.' -KeyColor Yellow
        Show-Option '4' 'Load CustomBoxers And Start / Restart Bruisers' 'Sync folder fighters, verify saved roster, then start in windowed mode.' -KeyColor Yellow
        Show-Option '9' 'Create / Edit Custom Boxers' 'Full console creator with skills, appearance, gear, personality, edit and duplicate.' -KeyColor Yellow
        Show-Option '7' 'Hot Reload (Experimental) - No Restart' 'Test batch additions or tracked removals using Pause in a disposable non-Custom Quick Play match.' -KeyColor Yellow
        Show-Page 'Game Controls'
        Show-Option '5' 'Start / Restart Bruisers' 'Starts or safely restarts Bruisers in windowed mode when settings allow. Works before or after installing the mod.'
        Show-Option '6' 'Close Bruisers' 'Save and return to the game main menu before confirming.'
        Show-Page 'Career And Tools'
        Show-Option '10' 'Apply Enhanced Career Roster' 'Eligible first-week careers before the first fight.'
        Show-Option '11' 'Apply Custom Career Roster' 'Compatible full export; eligible first-week pre-fight career.'
        Show-Option '12' 'Prepare Early Amateur Fight'
        Show-Option '13' 'Repair Exported Roster'
        Show-Option '14' 'Restore Original Career'
        Show-Page 'Custom Roster++'
        Show-Option '15' 'Install Holiday Pack (Santa And The Grinch)' 'Needs the Enhanced Roster (option 1) first.'
        Show-Option '16' 'Remove Holiday Pack' 'Takes out the holiday looks, Santa and The Grinch.'
        $choice=Read-Choice 'Choose an option (Enter = exit)' @('1','2','0','8','3','4','5','6','7','9','10','11','12','13','14','15','16') '0'
        if($choice -eq '0'){Write-ModLog 'Launcher exited normally.';exit 0}
        if($choice -eq '8'){Open-ModSessionLog;continue}
        Write-ModLog "Main menu action: $choice."
        try{
            Invoke-ModExclusiveAction {Invoke-LauncherAction $choice}
        }catch{
            Write-ModWarning ('Launcher action stopped: '+$_.Exception.Message)
            Show-Note 'Returning to the launcher. No forced termination was used.'
        }
    }
}catch{
    Write-ModLog ('Launcher error: '+$_.Exception.Message) 'ERROR'
    Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red
    exit 1
}
