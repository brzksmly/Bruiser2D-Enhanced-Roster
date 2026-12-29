param([Parameter(Mandatory=$true)][ValidateSet('Install','Restore','InstallKimbo','LoadBoxers','HotLoadBoxers','InstallPack','RemovePack')][string]$Mode,[string]$InstallRoot,[string]$LoadReceiptPath)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'RosterRecovery.ps1')
. (Join-Path $PSScriptRoot 'CustomRoster.ps1')
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'GameControl.ps1')
. (Join-Path $PSScriptRoot 'FolderLaunchReceipt.ps1')
. (Join-Path $PSScriptRoot 'FolderOwnership.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
. (Join-Path $PSScriptRoot 'ExperimentalReload.ps1')
. (Join-Path $PSScriptRoot 'GameBackup.ps1')
. (Join-Path $PSScriptRoot 'HolidayCore.ps1')
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
. (Join-Path $PSScriptRoot 'CareerTools.ps1')
function Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant() }
function ChooseGame {
    if($InstallRoot){
        $selected=Join-Path ([IO.Path]::GetFullPath($InstallRoot)) 'data.win'
        if(!(Test-Path -LiteralPath $selected -PathType Leaf)){throw 'Game folder selected by the launcher is missing data.win.'}
        return $selected
    }
    $fromMods=[IO.Path]::GetFullPath((Join-Path $script:ModRoot '..\..\data.win'))
    if (Test-Path -LiteralPath $fromMods -PathType Leaf) { return $fromMods }
    Add-Type -AssemblyName System.Windows.Forms
    $dialog=New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title='Select Bruisers 2D Boxing data.win'
    $dialog.Filter='GameMaker data (data.win)|data.win'
    $dialog.FileName='data.win'
    $dialog.CheckFileExists=$true
    try { if($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.FileName } }
    finally { $dialog.Dispose() }
    return $null
}
function SaveBackup([string]$Source,[string]$Expected,[string]$Destination) {
    if((Hash $Source) -ne $Expected){throw 'Source backup hash mismatch. Nothing was replaced.'}
    if(!(Test-Path -LiteralPath $Destination)) { [IO.File]::Copy($Source,$Destination,$false) }
    if((Hash $Destination) -ne $Expected){throw 'Stored backup hash mismatch. Nothing was replaced.'}
}
function WritePatches([string]$Path,$Patches) {
    $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        foreach($patch in $Patches){
            $bytes=[Convert]::FromBase64String($patch.bytes)
            if([long]$patch.offset -lt 0 -or ([long]$patch.offset+$bytes.Length) -gt $stream.Length){throw 'Patch out of bounds.'}
            $stream.Position=[long]$patch.offset
            $stream.Write($bytes,0,$bytes.Length)
        }
        $stream.Flush()
    } finally { $stream.Dispose() }
}
function ReplaceVerified([string]$Temp,[string]$Target,[string]$Before,[string]$After,[string]$BackupDir) {
    if((Hash $Temp) -ne $After){throw 'Candidate verification failed. No replacement made.'}
    if((Hash $Target) -ne $Before){throw 'The game file changed while the installer was working. Close the game and retry.'}
    $swap=Join-Path $BackupDir ('swap-'+[Guid]::NewGuid().ToString('N')+'.bak')
    try { [IO.File]::Replace($Temp,$Target,$swap) }
    catch {
        if(!(Test-Path -LiteralPath $Target) -and (Test-Path -LiteralPath $swap)) { [IO.File]::Move($swap,$Target) }
        throw
    }
    if((Hash $Target) -ne $After){throw "Unexpected replacement verification error. Keep backup files in $BackupDir"}
    if(Test-Path -LiteralPath $swap){try{Remove-Item -LiteralPath $swap -Force}catch{Write-ModWarning "Swap backup was retained: $swap"}}
}
function WriteState($State,[string]$Path) {
    [IO.File]::WriteAllText($Path,(ConvertTo-Json -InputObject $State -Depth 6),(New-Object System.Text.UTF8Encoding($false)))
}
# The game draws Loc("UI_Menu_Version") on the main menu. Preserve
# that key and the developer's entire translated value; append a versioned
# suffix. Update from the verified original localization on each upgrade.
function AddMenuTranslation([string]$GameRoot,[string]$BackupDir,$State,[string]$StatePath){
    $relatives=@('loc\loc_terms.tsv','datafiles\loc\loc_terms.tsv')
    $marker=" | $script:ModName Enabled v$script:ModVersion"
    foreach($relative in $relatives){
        $target=Join-Path $GameRoot $relative
        if(!(Test-Path -LiteralPath $target -PathType Leaf)){continue}
        $tmp=$null
        try {
            $before=Hash $target
            $source=$target
            $original=$before
            if($State.localeRelativePath -eq $relative -and $before -eq $State.localePatchedSHA256){
                $original=$State.localeOriginalSHA256
                if($original -notmatch '^[A-F0-9]{64}$'){throw 'Invalid original localization backup ID.'}
                $source=Join-Path $BackupDir ('loc-'+$original+'.tsv')
                if(!(Test-Path -LiteralPath $source) -or (Hash $source) -ne $original){throw 'Original localization backup missing or changed.'}
            }
            $bytes=[IO.File]::ReadAllBytes($source)
            $bom=($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)
            $codec=[System.Text.UTF8Encoding]::new($bom,$true)
            $skip=0;if($bom){$skip=3}
            $raw=$codec.GetString($bytes,$skip,$bytes.Length-$skip)
            # Keep each original line ending, tab, and other row unchanged.
            $parts=[regex]::Split($raw,'(\r\n|\n|\r)')
            if($parts.Count -lt 3){continue}
            $header=[string[]]($parts[0] -split "`t")
            $keyIndex=[Array]::IndexOf($header,'Keys')
            if($keyIndex -lt 0){continue}
            $rowIndex=-1;$count=0
            for($i=2;$i -lt $parts.Count;$i+=2){
                $cells=$parts[$i] -split "`t"
                if($cells.Count -le $keyIndex){continue}
                if($cells[$keyIndex] -ceq 'Roster Mod v0.1'){throw 'Untracked old mod localization. Verify game files before updating the menu label.'}
                if($cells[$keyIndex] -ceq 'UI_Menu_Version'){$rowIndex=$i;$count++}
            }
            if($count -ne 1){continue}
            $cells=[string[]]($parts[$rowIndex] -split "`t")
            if($cells.Count -ne $header.Count){throw 'Unexpected version translation row format.'}
            $changed=0
            for($i=0;$i -lt $cells.Count;$i++){
                if($i -eq $keyIndex -or $header[$i] -match '^(?:comments?|notes?|context|description|id|type|speaker)$' -or [string]::IsNullOrWhiteSpace($cells[$i])){continue}
                if($cells[$i] -match '(?:Roster Mod|Enhanced Roster|Enhanced Bruiser2D) (?:Enabled )?v\d+\.\d+'){throw 'Untracked mod version text. Verify game files before updating the menu label.'}
                $cells[$i]+=$marker
                $changed++
            }
            if($changed -eq 0){throw 'No readable developer version translations found.'}
            $parts[$rowIndex]=$cells -join "`t"
            $updated=$parts -join ''
            $locBackup=Join-Path $BackupDir ('loc-'+$original+'.tsv')
            SaveBackup $source $original $locBackup
            # Same drive as the target: Windows File.Replace is atomic.
            $tmp=Join-Path $BackupDir ('loc-temp-'+[Guid]::NewGuid().ToString('N')+'.tsv')
            [IO.File]::WriteAllText($tmp,$updated,$codec)
            $after=Hash $tmp
            if($before -ne $after){ReplaceVerified $tmp $target $before $after $BackupDir}
            $State.localeRelativePath=$relative
            $State.localeOriginalSHA256=$original
            $State.localePatchedSHA256=$after
            WriteState $State $StatePath
            Show-OK "Game menu: $script:ModName Enabled v$script:ModVersion (developer version preserved)."
            return
        }catch{
            Write-ModWarning ('Menu version not updated: '+$_.Exception.Message)
            return
        }finally{if($tmp -and (Test-Path -LiteralPath $tmp)){Remove-Item -LiteralPath $tmp -Force}}
    }
    Write-ModWarning 'Menu translation file not found or unsupported. The original developer version is preserved; the mod version is shown in setup.'
}
function Assert-ModPackDiskSpace([string]$Path,[long]$Size){
    $drive=New-Object System.IO.DriveInfo([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path)))
    if($drive.AvailableFreeSpace -lt ($Size+200MB)){throw 'Not enough free disk space. About 725 MB is needed while the game file is updated.'}
}
# Adds the two holiday boxers when they are missing. Existing profiles and fighters are kept.
function Add-ModHolidayBoxers([string]$GameRoot,[string]$BackupDir){
    $folder=Join-Path $GameRoot 'mods\Taes Enhanced Roster\CustomBoxers'
    [void](New-Item -ItemType Directory -Path $folder -Force)
    $have=@(Get-CreatorInventory $folder | ForEach-Object {[string]$_.row.nameID})
    foreach($item in @(@('Santa Claus','Santa_Claus.json'),@('The Grinch','The_Grinch.json'))){
        $target=Join-Path $folder $item[1]
        if($have -contains $item[0] -or $have.Count -ge 200 -or (Test-Path -LiteralPath $target)){continue}
        $from=Join-Path (Join-Path $PSScriptRoot 'Examples') $item[1]
        Copy-ModVerifiedFile $from $target (Get-ModFileSHA256 $from)
        $have+=$item[0]
    }
    if(!(Start-BoxerFolderSetup $GameRoot $BackupDir -OnlyNames @('Santa Claus','The Grinch'))){
        Show-Note 'Santa Claus and The Grinch are in CustomBoxers. Use Create Boxer > Update Folder to add them to Quick Play.'
    }
}
# Santa Claus and The Grinch belong to the pack, so they leave with it. The files and the saved list
# are backed up first. Every other boxer is kept, including any with a similar name.
function Remove-ModHolidayBoxers([string]$GameRoot,[string]$BackupDir){
    $names=@('Santa Claus','The Grinch')
    $folder=Join-Path $GameRoot 'mods\Taes Enhanced Roster\CustomBoxers'
    foreach($file in @('Santa_Claus.json','The_Grinch.json')){
        $path=Join-Path $folder $file
        if(!(Test-Path -LiteralPath $path -PathType Leaf)){continue}
        $rows=@(ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path)))
        if($rows.Count -eq 1 -and $rows[0] -is [array]){$rows=@($rows[0])}
        if($rows.Count -ne 1 -or $names -cnotcontains [string]$rows[0].nameID){Show-Note "$file holds other boxers, so it was kept.";continue}
        $kept=Join-Path $BackupDir ('holiday-'+(Get-Date).ToString('yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,6)+'-'+$file)
        [IO.File]::Move($path,$kept)
    }
    $count=0
    foreach($entry in @(Get-SettingsTargets)){
        if(!(Test-Path -LiteralPath $entry.path -PathType Leaf)){continue}
        $before=Hash $entry.path;$data=Read-PreservedText $entry.path
        $token=Get-RosterToken $data.text
        if($null -eq $token){continue}
        $remove=@()
        for($i=0;$i -lt $token.rows.Count;$i++){if($names -ccontains [string]$token.rows[$i].nameID){$remove+=[pscustomobject]@{index=$i}}}
        if($remove.Count -eq 0){continue}
        if($remove.Count -eq $token.rows.Count){Show-Note 'Santa Claus and The Grinch are your only saved boxers, so they were kept.';continue}
        $updated=Set-RosterToken $data.text $token (Remove-FolderSlots $token $remove)
        if((Get-RosterToken $updated).rows.Count -ne ($token.rows.Count-$remove.Count)){throw 'The saved boxer list did not pass its check. It was not changed.'}
        SaveBackup $entry.path $before (Join-Path $BackupDir ('settings-recovery-'+$entry.tag+'-'+$before+'.json'))
        $tmp=$entry.path+'.tae-holiday-'+[Guid]::NewGuid().ToString('N')
        try{
            [IO.File]::WriteAllText($tmp,$updated,$data.codec)
            Assert-CustomGameClosed $GameRoot
            ReplaceVerified $tmp $entry.path $before (Hash $tmp) (Split-Path -Parent $entry.path)
        }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
        $count+=$remove.Count
    }
    Write-ModLog "Holiday Pack: $count saved boxer(s) removed."
}
# A career boxer that uses Santa's or The Grinch's look can go back to its own name and look.
function Reset-ModHolidayCareers([string]$GameRoot){
    foreach($entry in @(Get-ModSpecialCareers $GameRoot)){
        try{
            Show-Note "$($entry.name) in $($entry.slot) was imported from $($entry.own). The holiday look goes away with the pack."
            $answer=Read-Choice "Bring back the name and look of $($entry.own)? (Y/N, Enter = Y)" @('Y','N') 'Y'
            if($answer -eq 'Y'){Show-OK (Reset-ModSpecialCareer $GameRoot $entry)}else{Show-Note "$($entry.name) keeps the name."}
        }catch{Write-ModWarning ('Career look: '+$_.Exception.Message)}
    }
}
function Install-ModHolidayPack([string]$GameRoot,[string]$WorkDir,[string]$BackupDir,[string]$Path,[string]$Current,$Known){
    if($Current -ceq $Known.holidayPatchedSHA256){Show-OK 'The Holiday Pack is already in data.win.'}
    else{
        $state=Get-ModPackState $Current $Known
        if($state -eq 'NoRoster'){throw 'Enhanced Roster is not installed. Open the Roster tab, select Install / Update, then install the pack.'}
        if($state -eq 'OldRoster'){throw 'Your Enhanced Roster is an older version. Open the Roster tab, select Install / Update, then install the pack.'}
        if($state -eq 'BrokenPack'){throw 'This is the first Holiday Pack build, which stops the game. Select Remove Pack, then install the pack again.'}
        if($state -notin @('Ready','OldPack')){throw 'This game version is not supported by the Holiday Pack yet. Nothing was changed.'}
        $clean=Save-ModOriginalBackup $GameRoot $Known.originalSHA256
        if(!$clean){throw 'The original game backup is missing. In Steam use Verify integrity of game files, install the Enhanced Roster again, then install the pack.'}
        $update=($state -eq 'OldPack');$need=[long]$Known.holidaySize;if($update){$need+=$Known.size}
        Assert-ModPackDiskSpace $Path $need
        if($update){Show-Note 'Updating the Holiday Pack in data.win. This can take a minute.'}
        else{Show-Note 'Adding the Holiday Pack to data.win. This can take a minute.'}
        if(!('TaeHolidayPatch' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'HolidayPatch.cs')}
        $tmp=Join-Path $WorkDir ('work-'+[Guid]::NewGuid().ToString('N')+'.win');$roster=$Path;$base=''
        try{
            if($update){
                # An older pack is never edited. The roster version is made again from the clean backup.
                $base=Join-Path $WorkDir ('work-'+[Guid]::NewGuid().ToString('N')+'.win')
                [IO.File]::Copy($clean,$base,$false);WritePatches $base @($Known.patches);$roster=$base
            }
            [TaeHolidayPatch]::Apply($roster,(Join-Path $PSScriptRoot 'HolidayPack.txt'),$tmp,$Known.patchedSHA256,$Known.holidayPatchedSHA256)
            Assert-CustomGameClosed $GameRoot
            ReplaceVerified $tmp $Path $Current $Known.holidayPatchedSHA256 $BackupDir
        }finally{foreach($file in @($tmp,$base)){if($file -and (Test-Path -LiteralPath $file)){Remove-Item -LiteralPath $file -Force}}}
        if($update){Show-OK 'Holiday Pack updated.'}else{Show-OK 'Holiday Pack added to data.win.'}
    }
    try{Add-ModHolidayBoxers $GameRoot $BackupDir}
    catch{Write-ModWarning ('The looks are installed, but the boxers could not be added: '+$_.Exception.Message)}
    Set-ModPackSkin $GameRoot $true
    Show-OK 'Holiday Pack ready. Find Santa Claus and The Grinch in Quick Play > Custom.'
}
function Remove-ModHolidayPack([string]$GameRoot,[string]$WorkDir,[string]$BackupDir,[string]$Path,[string]$Current,$Known){
    if($Current -notin (@($Known.holidayPatchedSHA256,$Known.holidayBrokenSHA256)+@($Known.holidayPreviousSHA256))){
        # Steam already took the looks out. Clear what the pack left behind.
        if(Test-ModPackInGame $GameRoot){throw 'data.win was changed by something else. Nothing was removed.'}
        Reset-ModHolidayCareers $GameRoot
        Set-ModPackSkin $GameRoot $false
        Remove-ModHolidayBoxers $GameRoot $BackupDir
        Show-OK 'Santa Claus and The Grinch removed. The holiday looks were already gone from data.win.'
        return
    }
    # Rebuild the roster version from the clean backup.
    $clean=Save-ModOriginalBackup $GameRoot $Known.originalSHA256
    if(!$clean){throw 'The original game backup is missing. In Steam use Verify integrity of game files, then install the Enhanced Roster again. Open this launcher before you play.'}
    Assert-ModPackDiskSpace $Path $Known.size
    Show-Note 'Removing the Holiday Pack from data.win. This can take a minute.'
    $tmp=Join-Path $WorkDir ('work-'+[Guid]::NewGuid().ToString('N')+'.win')
    try{
        [IO.File]::Copy($clean,$tmp,$false)
        WritePatches $tmp @($Known.patches)
        Assert-CustomGameClosed $GameRoot
        ReplaceVerified $tmp $Path $Current $Known.patchedSHA256 $BackupDir
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
    Reset-ModHolidayCareers $GameRoot
    Set-ModPackSkin $GameRoot $false
    Remove-ModHolidayBoxers $GameRoot $BackupDir
    Show-OK 'Holiday Pack removed, with Santa Claus and The Grinch. Your roster, careers and other boxers were kept.'
}
# Run the career converter in a separate Windows PowerShell process so an
# exit/cancel/error inside it cannot undo or misreport the completed install.
function Show-InstalledRoster([bool]$KnownBuild){
    Show-Page 'Game Roster Installed Successfully'
    Show-OK "$($known.updatedStrings) existing fighter name labels updated."
    if($KnownBuild){
        Show-OK '60 real-boxer default Edit Roster presets installed.'
        Show-OK 'New careers default to My Roster on the verified build.'
        Show-Note 'Setup initializes an empty saved custom roster with 60 fighters and appends missing CustomBoxers profiles.'
    }else{
        Show-Note 'Newer build: 60-preset import included; automatic editor and career defaults not verified.'
        Show-Note 'Import resources\Tae_Real_Boxers_60.json in Edit Roster for the full preset roster.'
    }
    Show-OK 'Quick Play fighter stats are unchanged.'
    Show-OK ('Original game backup kept beside data.win: '+$script:ModBackupName)
}
function StartCareerSetup([string]$InstalledGameRoot){
    try{
        Show-Page 'Optional Career Mode Enhancement'
        Show-Note 'Up to 89 real-boxer conversions: 50 professional and 39 bare-knuckle.'
        Show-Note 'Real-fighter looks, balanced skills, and a shuffleable elite top ten.'
        Show-Note 'Early amateur real-boxer profiles keep the original low skill budgets; lower-ranked fictional opponents remain.'
        Show-Note 'Your name, appearance and starting skill points are preserved. No export needed.'
        Show-Option '1' 'Install Updated Rosters For Career Mode.'
        Show-Option '2' 'Skip Career Setup For Now'
        $choice=Read-Choice 'Choose 1 or 2 (Enter = 2)' @('1','2') '2'
        if($choice -eq '2'){
            Show-Note 'Selected: Skip career setup. Game roster installed; set up career later if desired.'
            return
        }
        Show-Note 'Selected: Install Updated Rosters for Career Mode.'
        $careerScript=Join-Path $PSScriptRoot 'CareerMod.ps1'
        if(!(Test-Path -LiteralPath $careerScript -PathType Leaf)){throw 'Career converter missing; re-extract the complete mod ZIP.'}
        $windowsPowerShell=Join-Path $PSHOME 'powershell.exe'
        if($script:ModGuiEnabled){$careerExit=Invoke-ModHiddenScript $careerScript @('-GameRoot',$InstalledGameRoot)}
        else{& $windowsPowerShell -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File $careerScript -GameRoot $InstalledGameRoot;$careerExit=[int]$LASTEXITCODE}
        if($careerExit -ne 0){Write-ModWarning 'Career setup did not finish. The game roster is still installed.'}
    }catch{
        Write-ModWarning ('Career setup could not continue: '+$_.Exception.Message)
        Show-Note 'The game roster is installed. See README to run career setup later.'
    }
}

try{
    if($Mode -eq 'HotLoadBoxers'){
        Show-Page 'Experimental Hot Reload' -Color Yellow
        $path=ChooseGame
        if(!$path){exit 2}
        if([IO.Path]::GetFileName($path) -ine 'data.win'){throw 'Please select Bruisers data.win.'}
        $gameRoot=Split-Path -Parent $path
        $known=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json')))
        if((Get-ModBaseGameHash $path) -notin (@($known.patchedSHA256,$known.holidayPatchedSHA256)+@($known.holidayPreviousSHA256))){throw 'Hot reload experiment is limited to the exact inspected enhanced build. Use option 4 otherwise.'}
        $running=@(Get-BruisersProcesses $gameRoot)
        if($running.Count -ne 1){throw 'Start one Bruisers game instance before choosing option 7.'}
        $gamePid=[int]$running[0].Id
        $backupDir=Join-Path (Join-Path $gameRoot 'mods\Taes Enhanced Roster') 'backups'
        [void](New-Item -ItemType Directory -Path $backupDir -Force)
        $result=Start-ExperimentalFolderReload $gameRoot $backupDir $gamePid
        if($result -eq 'Installed'){exit 0}
        exit 2
    }
    if($Mode -eq 'Restore'){Show-Page 'Restore Original Game'}elseif($Mode -eq 'InstallKimbo'){Show-Page 'Install Kimbo Slice'}elseif($Mode -eq 'LoadBoxers'){Show-Page 'Load Custom Boxer Files'}elseif($Mode -eq 'InstallPack'){Show-Page 'Install Holiday Pack'}elseif($Mode -eq 'RemovePack'){Show-Page 'Remove Holiday Pack'}else{Show-Page 'Installing Roster Mod...'}
    Show-Note 'Close Bruisers before continuing.'
    $path=ChooseGame
    if(!$path){Write-Host 'Cancelled.';exit 2}
    if([IO.Path]::GetFileName($path) -ine 'data.win'){throw 'Please select data.win.'}
    $gameRoot=Split-Path -Parent $path
    Assert-CustomGameClosed $gameRoot
    $modRoot=Join-Path $gameRoot 'mods\Taes Enhanced Roster'
    $backupDir=Join-Path $modRoot 'backups'
    [void](New-Item -ItemType Directory -Path $backupDir -Force)
    $statePath=Join-Path $backupDir 'install-state.json'
    $legacyStatePath=Join-Path $modRoot 'install-state.json'
    # Existing installations may store state in the original root. Move only
    # when there is no new state; no overwrite and no loss of backup identity.
    if(!(Test-Path -LiteralPath $statePath) -and (Test-Path -LiteralPath $legacyStatePath -PathType Leaf)){
        try{
            $legacyState=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($legacyStatePath))
            if($legacyState.originalSHA256 -notmatch '^[A-F0-9]{64}$' -or $legacyState.patchedSHA256 -notmatch '^[A-F0-9]{64}$'){throw 'Previous install state could not be safely migrated.'}
            [IO.File]::Move($legacyStatePath,$statePath)
        }catch{
            if($Mode -ne 'Restore'){throw}
            Write-ModWarning 'Old install state could not be migrated; using known game hashes and menu marker recovery.'
        }
    }
    $known=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json')))
    $state=$null
    if(Test-Path -LiteralPath $statePath){
        try{$state=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($statePath))}
        catch{
            if($Mode -ne 'Restore'){throw}
            $state=$null
            Write-ModWarning 'Install state unreadable; checking known game hashes and menu label directly.'
        }
    }
    Show-Note 'Checking the current game build...'
    # Free Punches is turned off first. Installs and restores work on the plain
    # game file; the launcher pauses ages again after an install.
    try{
        Repair-ModGameEdits $gameRoot
        if($Mode -notin @('LoadBoxers','InstallKimbo')){Clear-ModPausedAges $gameRoot}
    }catch{if($Mode -ne 'Restore'){throw};Write-ModWarning ('Cheat edits: '+$_.Exception.Message)}
    $current=Get-ModBaseGameHash $path
    if($Mode -eq 'LoadBoxers'){
        $enhanced=($current -in (@($known.patchedSHA256,$known.holidayPatchedSHA256)+@($known.holidayPreviousSHA256)) -or ($state -and $state.patchedSHA256 -eq $current -and $state.originalSHA256 -ne $current))
        if(!$enhanced){Show-Note 'The Enhanced Roster game patch is not installed or needs updating.';exit 3}
        if(Start-BoxerFolderSetup $gameRoot $backupDir $LoadReceiptPath -SyncManaged){exit 0}
        exit 2
    }
    if($Mode -eq 'InstallKimbo'){
        $enhanced=($current -in (@($known.patchedSHA256,$known.holidayPatchedSHA256)+@($known.holidayPreviousSHA256)) -or ($state -and $state.patchedSHA256 -eq $current -and $state.originalSHA256 -ne $current))
        if(!$enhanced){throw 'Install the Enhanced Roster mod before adding the custom Kimbo slot.'}
        if(Install-KimboCustomSlot $gameRoot $backupDir){exit 0}
        exit 2
    }
    if($Mode -eq 'InstallPack'){Install-ModHolidayPack $gameRoot $modRoot $backupDir $path $current $known;exit 0}
    if($Mode -eq 'RemovePack'){Remove-ModHolidayPack $gameRoot $modRoot $backupDir $path $current $known;exit 0}
    if($Mode -eq 'Restore'){
        $binaryRestored=$false
        $knownModHashes=@($known.patchedSHA256,$known.legacyPatchedSHA256,$known.previousPatchedSHA256,$known.previousNativePatchedSHA256,$known.previousEditorPatchedSHA256,$known.holidayPatchedSHA256,$known.holidayBrokenSHA256)+@($known.holidayPreviousSHA256)
        $restoreHash=$null
        if($current -eq $known.originalSHA256){$binaryRestored=$true}
        elseif($knownModHashes -contains $current){$restoreHash=$known.originalSHA256}
        elseif($state -and $state.originalSHA256 -match '^[A-F0-9]{64}$' -and $state.originalSHA256 -ne $state.patchedSHA256 -and $knownModHashes -notcontains $state.originalSHA256){
            if($current -eq $state.originalSHA256){$binaryRestored=$true}
            elseif($current -eq $state.patchedSHA256){$restoreHash=$state.originalSHA256}
        }
        if($restoreHash){
            try{
                $backup=Save-ModOriginalBackup $gameRoot $restoreHash
                if(!$backup){throw 'Verified original game backup missing or mismatched.'}
                $tmp=Join-Path $modRoot ('restore-'+[Guid]::NewGuid().ToString('N')+'.win')
                try{[IO.File]::Copy($backup,$tmp,$false);ReplaceVerified $tmp $path $current $restoreHash $backupDir}
                finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
                $binaryRestored=$true
            }catch{Write-ModWarning ('Game file restore incomplete: '+$_.Exception.Message)}
        }
        if($binaryRestored){Show-OK 'Original game data verified (default names, stats and career defaults restored).'}
        else{Write-ModWarning 'Original data.win could not be verified. Use Steam Verify integrity of game files; no unknown game build was overwritten.'}
        # Always check both known localization paths, even if data.win is
        # already clean or an older install lacks matching state.
        $menuRestored=Restore-MenuLabels $gameRoot $backupDir $state
        $rosterRestored=$false
        if($binaryRestored){$rosterRestored=Restore-SavedRoster $backupDir}
        else{Show-Note 'Saved roster reset deferred until the original game data is verified.'}
        if($binaryRestored){try{Reset-ModHolidayCareers $gameRoot;Set-ModPackSkin $gameRoot $false;if($current -in (@($known.holidayPatchedSHA256,$known.holidayBrokenSHA256)+@($known.holidayPreviousSHA256))){Remove-ModHolidayBoxers $gameRoot $backupDir}}catch{Write-ModWarning ('Holiday Pack cleanup: '+$_.Exception.Message);$rosterRestored=$false}}
        Show-Note 'Career saves and unrelated settings are preserved. Recovery backups retained.'
        if($binaryRestored -and $menuRestored -and $rosterRestored){
            Show-OK 'Default game roster restore complete. Launch Bruisers to confirm its defaults.'
            exit 0
        }
        Write-ModWarning 'Restore is incomplete. Follow the messages above; do not delete backups.'
        exit 1
    }
    $isPrevious=($current -eq $known.previousPatchedSHA256)
    $isPreviousNative=($current -eq $known.previousNativePatchedSHA256)
    $isPreviousEditor=($current -eq $known.previousEditorPatchedSHA256)
    # For older adaptive installations, rebuild from the verified clean original
    # rather than leaving the obsolete menu key behind.
    $isAdaptiveUpgrade=$false
    if($state -and $current -eq $state.patchedSHA256 -and !$isPrevious -and !$isPreviousNative -and !$isPreviousEditor -and $current -ne $known.patchedSHA256 -and $current -ne $known.holidayPatchedSHA256 -and $current -notin @($known.holidayPreviousSHA256) -and $current -ne $known.legacyPatchedSHA256){
        if($state.version -eq $script:ModVersion){
            Save-SettingsBeforeInstall $backupDir $false
            Show-InstalledRoster $false
            AddMenuTranslation $gameRoot $backupDir $state $statePath
            [void](Start-BoxerFolderSetup $gameRoot $backupDir)
            StartCareerSetup $gameRoot
            exit 0
        }
        if($state.originalSHA256 -notmatch '^[A-F0-9]{64}$'){throw 'Invalid previous install backup ID.'}
        $isAdaptiveUpgrade=$true
    }
    $isLegacy=($current -eq $known.legacyPatchedSHA256)
    $isKnownNew=($current -in (@($known.patchedSHA256,$known.holidayPatchedSHA256)+@($known.holidayPreviousSHA256)))
    $isOriginal=($current -eq $known.originalSHA256)
    $originalHash=$current
    $source=$path
    if($isLegacy -or $isPrevious -or $isPreviousNative -or $isPreviousEditor -or $isKnownNew -or $isAdaptiveUpgrade){
        $originalHash=$known.originalSHA256
        if($isAdaptiveUpgrade){$originalHash=$state.originalSHA256}
        $source=Find-ModOriginalBackup $gameRoot $originalHash
        if(!$source){throw 'Previous mod detected, but its verified original backup is missing. In Steam use Verify integrity of game files, then install again.'}
        Show-Note 'Previous install detected. Preserving the verified original backup.'
    }
    # Preserve settings first, and never label a cache from a patched game as original.
    Save-SettingsBeforeInstall $backupDir $isOriginal
    if($isOriginal -or $isLegacy -or $isPrevious -or $isPreviousNative -or $isPreviousEditor -or $isKnownNew -or $isAdaptiveUpgrade){
        # The one clean copy lives beside data.win, never in the mod folder.
        $source=Save-ModOriginalBackup $gameRoot $originalHash $source
        if(!$source){throw 'The original game backup could not be verified. Nothing was replaced.'}
    }
    $tmp=Join-Path $modRoot ('work-'+[Guid]::NewGuid().ToString('N')+'.win')
    try{
        if(!$isKnownNew){
            $patchSource=$path;if($isAdaptiveUpgrade){$patchSource=$source;if((Hash $source) -ne $originalHash){throw 'Previous adaptive backup hash mismatch.'}}
            [IO.File]::Copy($patchSource,$tmp,$false)
            if($isLegacy){
                Write-Host 'Upgrading earlier mod without touching the existing roster data.'
                WritePatches $tmp (@($known.nativeDefaultPatch)+@($known.editorDefaultPatches))
                $expected=$known.patchedSHA256
            }elseif($isPrevious){
                Write-Host 'Upgrading existing roster mod: defaulting new careers to My Roster.'
                WritePatches $tmp (@($known.nativeDefaultPatch,$known.menuRestorePatch)+@($known.editorDefaultPatches))
                $expected=$known.patchedSHA256
            }elseif($isPreviousNative){
                Write-Host 'Updating the menu label while preserving the original developer version.'
                WritePatches $tmp (@($known.menuRestorePatch)+@($known.editorDefaultPatches))
                $expected=$known.patchedSHA256
            }elseif($isPreviousEditor){
                Write-Host 'Updating Edit Roster with 60 real boxer presets.'
                WritePatches $tmp @($known.editorDefaultPatches)
                $expected=$known.patchedSHA256
            }elseif($isOriginal){
                Write-Host 'Known build: applying verified exact patch.'
                WritePatches $tmp @($known.patches)
                $expected=$known.patchedSHA256
            }else{
                Write-Host 'New build detected: searching for supported roster names and layout...'
                Add-Type -Path (Join-Path $PSScriptRoot 'AdaptivePatch.cs')
                $rows=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'roster-names.json')))
                [string[]]$originals=@($rows|ForEach-Object {$_.original})
                [string[]]$compact=@($rows|ForEach-Object {$_.gameName})
                [string[]]$full=@($rows|ForEach-Object {$_.fullName})
                Write-Host ([TaeRosterAdaptive]::Patch($tmp,$originals,$compact,$full))
                $expected=Hash $tmp
            }
            if((Hash $tmp) -ne $expected){throw 'Patched game hash check failed.'}
        }else{ $expected=$current }
        if($source -eq $path){$source=Save-ModOriginalBackup $gameRoot $originalHash $source;if(!$source){throw 'The original game backup could not be verified. Nothing was replaced.'}}
        # Keep the old localization backup metadata if the translated row is still installed.
        $oldState=$state
        $state=[pscustomobject]@{version=$script:ModVersion;originalSHA256=$originalHash;patchedSHA256=$expected;localeRelativePath=$null;localeOriginalSHA256=$null;localePatchedSHA256=$null}
        if($oldState -and $oldState.localeRelativePath -in @('loc\loc_terms.tsv','datafiles\loc\loc_terms.tsv')){
            $oldLoc=Join-Path $gameRoot $oldState.localeRelativePath
            if((Test-Path -LiteralPath $oldLoc) -and (Hash $oldLoc) -eq $oldState.localePatchedSHA256){
                $state.localeRelativePath=$oldState.localeRelativePath;$state.localeOriginalSHA256=$oldState.localeOriginalSHA256;$state.localePatchedSHA256=$oldState.localePatchedSHA256
            }
        }
        if(!$isKnownNew){ReplaceVerified $tmp $path $current $expected $backupDir}
        WriteState $state $statePath
        Show-InstalledRoster ($expected -in @($known.patchedSHA256,$known.holidayPatchedSHA256))
        AddMenuTranslation $gameRoot $backupDir $state $statePath
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
    [void](Start-BoxerFolderSetup $gameRoot $backupDir)
    StartCareerSetup $gameRoot
}catch{
    Write-ModLog ('Setup error: '+$_.Exception.Message) 'ERROR'
    Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red
    Write-Host 'If a Steam update is incompatible, send Atlas the new data.win. Do not force the patch.'
    exit 1
}
