# Windows/Steam game lifecycle. Never force-kill a process. The launcher
# verifies the process belongs to the selected game installation.
$script:BruisersSteamAppId='3740090'
$script:LauncherGameRoot=$null
. (Join-Path $PSScriptRoot 'WindowedStartup.ps1')

function Resolve-LauncherGameRoot {
    if($script:LauncherGameRoot -and (Test-Path -LiteralPath (Join-Path $script:LauncherGameRoot 'data.win') -PathType Leaf)){
        Assert-ModFolderMigration $script:LauncherGameRoot
        return $script:LauncherGameRoot
    }
    $root=[IO.Path]::GetFullPath((Join-Path $script:ModRoot '..\..'))
    if(Test-Path -LiteralPath (Join-Path $root 'data.win') -PathType Leaf){
        Assert-ModFolderMigration $root
        $script:LauncherGameRoot=$root
        return $root
    }
    Show-Note 'Select data.win in the Steam installation of Bruisers (Browse local files).'
    Add-Type -AssemblyName System.Windows.Forms
    $dialog=New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title='Select Bruisers 2D Boxing data.win'
    $dialog.Filter='GameMaker data (data.win)|data.win'
    $dialog.FileName='data.win'
    $dialog.CheckFileExists=$true
    try{
        if($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK){return $null}
        if([IO.Path]::GetFileName($dialog.FileName) -ine 'data.win'){throw 'Please select Bruisers data.win.'}
        $selected=[IO.Path]::GetFullPath((Split-Path -Parent $dialog.FileName))
        Assert-ModFolderMigration $selected
        $script:LauncherGameRoot=$selected
        return $script:LauncherGameRoot
    }finally{$dialog.Dispose()}
}
function Get-BruisersGameExecutables([string]$GameRoot){
    if(!(Test-Path -LiteralPath (Join-Path $GameRoot 'data.win') -PathType Leaf)){throw 'Bruisers data.win was not found in the selected folder.'}
    # The Steam launch uses the public app ID, not an assumed EXE filename.
    # Restrict termination requests to actual local game candidates.
    $all=@(Get-ChildItem -LiteralPath $GameRoot -Filter '*.exe' -File | Where-Object {$_.BaseName -notmatch '(?i)(?:uninst|unins\d*|setup|redist|crash|reporter|updater|installer|steamerror|vcredist|dxsetup)'})
    $named=@($all | Where-Object {$_.BaseName -match '(?i)(?:bruiser|boxing)'})
    if($named.Count -gt 0){return $named}
    if($all.Count -eq 1){return $all}
    if($all.Count -gt 1){
        # A title check below can distinguish game windows from helpers.
        return $all
    }
    throw 'No game executable found beside data.win. Extract the mod into the Steam game folder.'
}
function Get-BruisersProcesses([string]$GameRoot){
    $candidates=@(Get-BruisersGameExecutables $GameRoot)
    $paths=@($candidates | ForEach-Object {[IO.Path]::GetFullPath($_.FullName)})
    $names=@($candidates | ForEach-Object {$_.BaseName})
    foreach($proc in (Get-Process -ErrorAction SilentlyContinue)){
        $name=$null;try{$name=$proc.ProcessName}catch{continue}
        if($names -notcontains $name){continue}
        $path=$null;try{$path=$proc.Path}catch{}
        if([string]::IsNullOrWhiteSpace($path)){
            # An inaccessible matching process must never be treated as closed.
            try{if($proc.HasExited){continue}}catch{}
            try{$path=(Get-CimInstance Win32_Process -Filter ('ProcessId='+[int]$proc.Id) -ErrorAction Stop).ExecutablePath}catch{}
            if([string]::IsNullOrWhiteSpace($path)){throw "Could not verify process $name (PID $($proc.Id)). Close Bruisers manually or use the same Windows account."}
        }
        if($paths -notcontains [IO.Path]::GetFullPath($path)){
            # A second Bruisers installation may share the same settings.
            # Do not close it or silently modify those settings underneath it.
            $title=$null;try{$title=$proc.MainWindowTitle}catch{}
            if($name -match '(?i)bruiser' -or $title -match '(?i)bruisers'){
                throw 'Bruisers is running from a different installation. Close that copy or extract the launcher into its actual Steam folder.'
            }
            continue
        }
        try{if($proc.HasExited){continue}}catch{continue}
        $proc
    }
}
function Start-Bruisers([string]$GameRoot,[string]$PreferredSettings){
    $active=@(Get-BruisersProcesses $GameRoot)
    if($active.Count -gt 0){Show-OK 'Bruisers is already running.';return $true}
    # The updater loads this file without the pack functions.
    if(Get-Command Repair-ModGameEdits -ErrorAction SilentlyContinue){try{Repair-ModGameEdits $GameRoot}catch{Write-ModLog ('Game file check: '+$_.Exception.Message) 'WARN'}}
    if(Get-Command Sync-ModPackSkin -ErrorAction SilentlyContinue){Sync-ModPackSkin $GameRoot}
    Set-BruisersWindowedStartup $GameRoot $PreferredSettings
    if(@(Get-BruisersProcesses $GameRoot).Count -gt 0){Show-OK 'Bruisers reopened during startup preparation.';return $true}
    Show-Note 'Requesting Bruisers launch through Steam...'
    try{
        Start-Process -FilePath ('steam://rungameid/'+$script:BruisersSteamAppId) -ErrorAction Stop
        Write-ModLog 'Steam protocol launch request returned successfully.'
    }catch{
        # If the registered URL handler is unavailable, try the user's Steam
        # client installation. Do not bypass Steam or execute unknown files.
        $steam=$null
        try{$steam=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -Name SteamExe -ErrorAction Stop).SteamExe}catch{}
        if(!$steam -or [IO.Path]::GetFileName($steam) -ine 'steam.exe' -or !(Test-Path -LiteralPath $steam -PathType Leaf)){
            Write-ModWarning 'Steam launch handler unavailable. Open Steam and launch Bruisers from your Library.'
            return $false
        }
        try{Start-Process -FilePath $steam -ArgumentList @('-applaunch',$script:BruisersSteamAppId) -ErrorAction Stop;Write-ModLog 'Steam executable fallback launch request returned successfully.'}
        catch{Write-ModWarning ('Steam launch failed: '+$_.Exception.Message);return $false}
    }
    Show-Note 'Waiting for the game process (up to 45 seconds). Complete any Steam sign-in or update prompts.'
    $until=[DateTime]::UtcNow.AddSeconds(45)
    do{
        $running=@(Get-BruisersProcesses $GameRoot)
        if($running.Count -gt 0){Write-ModLog ('Verified running game PID(s): '+(@($running | ForEach-Object {$_.Id}) -join ','));Show-OK 'Bruisers is running.';Confirm-WindowedStartupSettings;return $true}
        Start-Sleep -Milliseconds 750
    }while([DateTime]::UtcNow -lt $until)
    Write-ModWarning 'Steam launch was requested, but the game process was not confirmed. It may still be starting or updating. Do not launch multiple copies.'
    return $false
}
function Close-Bruisers([string]$GameRoot){
    $active=@(Get-BruisersProcesses $GameRoot)
    if($active.Count -eq 0){Show-OK 'Bruisers is already closed.';return $true}
    Show-Note 'Save your game and back out to the MAIN MENU first. The launcher does not save a fight or career for you.'
    $ready=Read-Choice 'Close Bruisers normally now? (Y/N, Enter = N)' @('Y','N') 'N'
    if($ready -ne 'Y'){Show-Note 'Closing cancelled. The pending launcher action was stopped.';return $false}
    # Ask only verified game windows to close. A failed or blocked close
    # never falls back to Stop-Process, taskkill, or forced termination.
    $active=@(Get-BruisersProcesses $GameRoot)
    foreach($proc in $active){
        try{
            $proc.Refresh()
            if($proc.HasExited){continue}
            $name=$proc.ProcessName
            $title=$proc.MainWindowTitle
            $candidateCount=@(Get-BruisersGameExecutables $GameRoot).Count
            $isGameWindow=($name -match '(?i)(?:bruiser|boxing)' -or $title -match '(?i)bruisers' -or $candidateCount -eq 1)
            if(!$isGameWindow -or $proc.MainWindowHandle -eq [IntPtr]::Zero){
                Show-Note "Could not identify a closable game window for $name. Close Bruisers manually if needed."
                continue
            }
            if(!$proc.CloseMainWindow()){Show-Note 'Bruisers did not accept the normal close request. Please close it manually.'}
            else{Write-ModLog "Normal close request accepted by game PID $($proc.Id)."}
        }catch{Show-Note 'Bruisers may be closing. If needed, close the game manually.'}
    }
    Show-Note 'Waiting for Bruisers to exit (up to 30 seconds). Complete any in-game exit confirmation.'
    $until=[DateTime]::UtcNow.AddSeconds(30)
    do{
        if(@(Get-BruisersProcesses $GameRoot).Count -eq 0){
            # Allow final settings/Steam exit activity a brief settling period,
            # then recheck before a caller writes or starts the game.
            Start-Sleep -Seconds 2
            if(@(Get-BruisersProcesses $GameRoot).Count -eq 0){Show-OK 'Bruisers is closed.';return $true}
        }
        Start-Sleep -Milliseconds 750
    }while([DateTime]::UtcNow -lt $until)
    Write-ModWarning 'Bruisers has not fully exited. No roster changes or restart will be attempted. Close the game and try again.'
    return $false
}
function Restart-Bruisers([string]$GameRoot,[string]$PreferredSettings){
    if(!(Close-Bruisers $GameRoot)){return $false}
    return (Start-Bruisers $GameRoot $PreferredSettings)
}
