# Starts from a private copy of the installed updater after the dashboard closes.
# Downloads only the configured public GitHub release and keeps rollback files.
param([Parameter(Mandatory=$true)][string]$ModRoot,[Parameter(Mandatory=$true)][string]$Version,[Parameter(Mandatory=$true)][int]$ParentPid,[Parameter(Mandatory=$true)][long]$ParentStartTicks)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot 'UpdateCore.ps1')
. (Join-Path $PSScriptRoot 'MigrationCore.ps1')
. (Join-Path $PSScriptRoot 'UpdateInstallCore.ps1')
. (Join-Path $PSScriptRoot 'GameControl.ps1')
. (Join-Path $PSScriptRoot 'ActionLock.ps1')
. (Join-Path $PSScriptRoot 'GuiProcess.ps1')
$form=New-Object System.Windows.Forms.Form
$form.Text='Tae''s Enhanced Bruiser2D | Launcher Update'
$form.Size=[System.Drawing.Size]::new(560,200)
$form.StartPosition='CenterScreen';$form.FormBorderStyle='FixedDialog';$form.ControlBox=$false
$form.BackColor=[System.Drawing.Color]::FromArgb(26,26,28);$form.ForeColor=[System.Drawing.Color]::White
$label=New-Object System.Windows.Forms.Label
$label.Location=[System.Drawing.Point]::new(20,20);$label.Size=[System.Drawing.Size]::new(500,72)
$label.Font=[System.Drawing.Font]::new('Segoe UI',11)
$form.Controls.Add($label)
$progress=New-Object System.Windows.Forms.ProgressBar
$progress.Location=[System.Drawing.Point]::new(20,108);$progress.Size=[System.Drawing.Size]::new(500,22)
$progress.Style='Marquee';$form.Controls.Add($progress)
function Set-UpdateProgress([string]$Message){$label.Text=$Message;$form.Refresh();[System.Windows.Forms.Application]::DoEvents()}
function Assert-UpdateGameClosed {
    if(@(Get-BruisersProcesses $game).Count -ne 0){throw 'Bruisers is running. Save and close the game before installing updates.'}
}
$mutex=$null;$owned=$false;$restart=$false;$resultMessage='';$successful=$false
try{
    $form.Show()
    Set-UpdateProgress 'Waiting for the launcher to close...'
    $root=Assert-ModPlainPath $ModRoot
    if([IO.Path]::GetFileName($root) -cne 'Taes Enhanced Roster' -or [IO.Path]::GetFileName((Split-Path -Parent $root)) -ine 'mods'){throw 'Invalid target mod installation.'}
    $game=[IO.Path]::GetFullPath((Join-Path $root '..\..'))
    $resources=Join-Path $root 'resources'
    $parent=$null
    try{$parent=[Diagnostics.Process]::GetProcessById($ParentPid)}catch [ArgumentException]{}
    if($null -ne $parent){
        try{
            if(!$parent.HasExited){
                if($parent.StartTime.ToUniversalTime().Ticks -ne $ParentStartTicks){throw 'Launcher process identity changed.'}
                if(!$parent.WaitForExit(25000)){throw 'The launcher did not close. Cancel active actions and try again.'}
            }
        }finally{$parent.Dispose()}
    }
    $mutex=[System.Threading.Mutex]::new($false,'Local\BruiserEnhancedRosterDashboard')
    try{$owned=$mutex.WaitOne(10000)}catch [System.Threading.AbandonedMutexException]{$owned=$true}
    if(!$owned){throw 'A launcher window is still running. No update was installed.'}
    $restart=$true
    Invoke-ModExclusiveAction {
        Assert-UpdateGameClosed
        if(Test-Path -LiteralPath (Join-Path $root 'update-transaction.json')){throw 'An incomplete update transaction must be recovered first.'}
        if(Test-Path -LiteralPath (Join-Path $game 'mods\TaeRosterMod')){throw 'Complete the old-folder migration first.'}
        # Do not patch a mod from a second install or unexpectedly older release.
        $installed=([IO.File]::ReadAllText((Join-Path $resources 'mod-version.txt'))).Trim()
        if((ConvertTo-ModUpdateVersion $Version) -le (ConvertTo-ModUpdateVersion $installed)){throw 'The selected release is no longer newer than the installed launcher.'}
        $config=Get-ModUpdateConfiguration (Join-Path $resources 'update-config.json')
        if(!$config.repository){throw 'GitHub is not configured for this installation.'}
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        Set-UpdateProgress "Checking published release v$Version..."
        $endpoint='https://api.github.com/repos/'+$config.repository+'/releases/latest'
        $headers=@{'Accept'='application/vnd.github+json';'User-Agent'='Taes-Enhanced-Roster';'X-GitHub-Api-Version'='2022-11-28'}
        $release=Invoke-RestMethod -UseBasicParsing -Method Get -Uri $endpoint -Headers $headers -TimeoutSec 12 -MaximumRedirection 0 -ErrorAction Stop
        $result=Get-ModUpdateResult $release $installed $config.repository
        if($result.status -ne 'Available' -or $result.version -cne $Version){throw 'The latest release changed or is incomplete. Check again.'}
        $assetName="Bruiser_Enhanced_Roster_v$Version.zip"
        $asset=@($release.assets | Where-Object {$_.name -ceq $assetName})[0]
        $checksum=@($release.assets | Where-Object {$_.name -ceq ($assetName+'.sha256')})[0]
        if([long]$asset.size -gt 33554432 -or [long]$checksum.size -gt 4096){throw 'The server reports an unexpectedly large launcher update.'}
        $recovery=New-ModRecoveryDirectory $game 'update'
        $baseUrl='https://github.com/'+$config.repository+'/releases/download/v'+$Version+'/'
        $archive=Join-Path $recovery $assetName
        $shaFile=Join-Path $recovery ($assetName+'.sha256')
        Set-UpdateProgress 'Downloading checksum and release ZIP from GitHub...'
        $shaSize=Save-ModGitHubAsset ([uri]($baseUrl+$assetName+'.sha256')) $shaFile 4096
        $zipSize=Save-ModGitHubAsset ([uri]($baseUrl+$assetName)) $archive 33554432
        if($zipSize -ne [long]$asset.size -or $shaSize -ne [long]$checksum.size){throw 'Download sizes differ from GitHub release metadata.'}
        Set-UpdateProgress 'Verifying the SHA-256 checksum and release files...'
        $expected=Get-ModReleaseSha256 $shaFile $assetName
        if((Get-ModFileSHA256 $archive) -cne $expected){throw 'The ZIP did not match its published SHA-256 checksum. No launcher files changed.'}
        foreach($pair in @([pscustomobject]@{meta=$asset;path=$archive},[pscustomobject]@{meta=$checksum;path=$shaFile})){
            if($pair.meta.digest){
                $digest=[string]$pair.meta.digest
                $digestMatch=[regex]::Match($digest,'^sha256:([A-Fa-f0-9]{64})$')
                if(!$digestMatch.Success -or $digestMatch.Groups[1].Value.ToUpperInvariant() -cne (Get-ModFileSHA256 $pair.path)){throw 'The download did not match the GitHub asset digest.'}
            }
        }
        $stage=Join-Path $recovery 'staged'
        $records=@(Expand-ModVerifiedRelease $archive $stage $Version $config.repository)
        Assert-UpdateGameClosed
        Set-UpdateProgress 'Backing up and installing launcher files. Do not close this updater...'
        Install-ModStagedRelease $root $recovery $records {Assert-UpdateGameClosed}
        Set-UpdateProgress "Installed v$Version. Restarting the launcher..."
        $script:successful=$true
        $script:resultMessage="Launcher updated to v$Version. CustomBoxers, backups, saves and game files were not overwritten. Previous launcher files: $recovery"
    }
}catch{
    $resultMessage=$_.Exception.Message
    if($resultMessage.Length -gt 1600){$resultMessage=$resultMessage.Substring(0,1600)}
}finally{
    $form.Close();$form.Dispose()
    if($owned -and $null -ne $mutex){$mutex.ReleaseMutex()}
    if($null -ne $mutex){$mutex.Dispose()}
}
# The result is shown inside the launcher when it opens again. A window only appears if it cannot open.
$told=$false
if($restart -and !(Test-Path -LiteralPath (Join-Path $root 'update-transaction.json')) -and (Test-Path -LiteralPath (Join-Path $root 'resources\LauncherAsk.ps1') -PathType Leaf)){
    try{[IO.File]::WriteAllText((Join-Path $root 'update-result.txt'),$resultMessage);$told=$true}catch{}
}
if($told){}
elseif($successful){[void][System.Windows.Forms.MessageBox]::Show($resultMessage,'Tae''s Enhanced Bruiser2D - Updated','OK','Information')}
else{[void][System.Windows.Forms.MessageBox]::Show($resultMessage,'Tae''s Enhanced Bruiser2D - Update stopped','OK','Warning')}
if($restart -and !(Test-Path -LiteralPath (Join-Path $root 'update-transaction.json'))){
    try{
        $bootstrap=Join-Path $root 'resources\GuiBootstrap.ps1'
        if(Test-Path -LiteralPath $bootstrap -PathType Leaf){
            Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList (Get-ModProcessArguments $bootstrap) -WorkingDirectory $root -WindowStyle Normal -ErrorAction Stop
        }
    }catch{[void][System.Windows.Forms.MessageBox]::Show('Reopen Enhanced Roster.bat manually.','Tae''s Enhanced Bruiser2D','OK','Information')}
}
