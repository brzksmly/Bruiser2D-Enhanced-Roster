# Local release metadata validation; no game reads, writes or process control.
function ConvertTo-ModUpdateVersion([string]$Value){
    if($Value -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'){throw 'Expected a stable three-part mod version.'}
    try{return [version]$Value}catch{throw 'Invalid mod version.'}
}
function Test-ModUpdateRepository([string]$Repository){
    return ($Repository -cmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_][A-Za-z0-9_.-]{0,99}$')
}
function Get-ModUpdateConfiguration([string]$ConfigPath){
    if(!(Test-Path -LiteralPath $ConfigPath -PathType Leaf)){throw 'Update configuration is missing.'}
    $config=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($ConfigPath))
    if($null -eq $config.repository -or $config.repository -isnot [string] -or $config.autoCheck -isnot [bool]){throw 'Invalid update configuration.'}
    if($config.repository -and !(Test-ModUpdateRepository $config.repository)){throw 'Invalid GitHub repository address.'}
    return $config
}
function New-ModUpdateResult([string]$Status,[string]$Message,[string]$Version='',[string]$ReleaseUrl=''){
    return [pscustomobject]@{status=$Status;message=$Message;version=$Version;releaseUrl=$ReleaseUrl}
}
function Get-ModUpdateResult($Release,[string]$InstalledVersion,[string]$Repository){
    if(!(Test-ModUpdateRepository $Repository)){throw 'Invalid GitHub repository address.'}
    $installed=ConvertTo-ModUpdateVersion $InstalledVersion
    if($null -eq $Release -or $Release.draft -isnot [bool] -or $Release.prerelease -isnot [bool] -or $Release.draft -or $Release.prerelease){
        throw 'The server did not return a published stable release.'
    }
    $tag=[string]$Release.tag_name
    if($tag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$'){throw 'Latest release does not use a supported vX.Y.Z tag.'}
    $version=$tag.Substring(1)
    $latest=ConvertTo-ModUpdateVersion $version
    if($latest -le $installed){
        return (New-ModUpdateResult 'Current' "Up to Date. v$InstalledVersion is installed; no newer stable release is available." $version)
    }
    $expected="Bruiser_Enhanced_Roster_v$version.zip"
    $archive=@($Release.assets | Where-Object {$_.name -ceq $expected -and $_.state -ceq 'uploaded' -and $_.size -gt 0})
    $checksum=@($Release.assets | Where-Object {$_.name -ceq ($expected+'.sha256') -and $_.state -ceq 'uploaded' -and $_.size -gt 0})
    if($archive.Count -ne 1 -or $checksum.Count -ne 1){
        return (New-ModUpdateResult 'Incomplete' "v$version exists, but its player ZIP or checksum is missing. Try later." $version)
    }
    # Construct, rather than follow, a URL from the validated repository and tag.
    return (New-ModUpdateResult 'Available' "v$version is available. Choose Install Update or view its release page." $version "https://github.com/$Repository/releases/tag/$tag")
}

# Shared, offline-testable footer states. A pending update remains actionable
# after a safety check defers installation; inconclusive checks never say Current.
function Get-ModUpdateFooterView([string]$State){
    $caption='';$button='Check for Updates';$enabled=$true;$tone='Normal'
    switch($State){
        'Ready' {}
        'Checking' {$caption='Checking...';$button='Checking...';$enabled=$false}
        'Current' {$caption='Up to Date';$tone='Success'}
        'Available' {$caption='Update Ready';$button='Install Update'}
        'GameRunning' {$caption='Close Game';$button='Install Update';$tone='Warning'}
        'Busy' {$caption='Save Edits';$button='Install Update';$tone='Warning'}
        'WrongRoot' {$caption='Wrong Folder';$button='Install Update';$tone='Warning'}
        'Installing' {$caption='Updating...';$button='Installing...';$enabled=$false}
        'InstallFailed' {$caption='Install Failed';$button='Install Update';$tone='Warning'}
        'Incomplete' {$caption='Incomplete';$tone='Warning'}
        'NotConfigured' {$caption='Not Configured';$tone='Warning'}
        default {$caption='Check Failed';$tone='Warning'}
    }
    return [pscustomobject]@{caption=$caption;button=$button;enabled=$enabled;tone=$tone}
}
function Get-ModUpdateInstallIntent([bool]$Startup,[bool]$AutoInstall){
    if(!$Startup){return 'Manual'}
    if($AutoInstall){return 'Automatic'}
    return 'Offer'
}

# Background update-check transport, shared by the launcher and offline tests.
# Only a unique temporary result JSON is written; no game or mod data changes.
function Write-ModUpdateResultFile([string]$Path,$Result){
    $partial=$Path+'.tmp'
    $ownedPartial=$false
    try{
        if([IO.File]::Exists($Path)){throw 'The update result path is already in use.'}
        $json=ConvertTo-Json -InputObject $Result -Compress -Depth 3
        $bytes=[System.Text.UTF8Encoding]::new($false).GetBytes($json)
        $stream=[IO.File]::Open($partial,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $ownedPartial=$true
        try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
        [IO.File]::Move($partial,$Path)
    }finally{
        if($ownedPartial -and [IO.File]::Exists($partial)){Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue}
    }
}
function Read-ModUpdateResultFile([string]$Path){
    $file=Get-Item -LiteralPath $Path -ErrorAction Stop
    if($file.PSIsContainer -or $file.Length -le 0 -or $file.Length -gt 32768){throw 'Update worker produced an invalid result file.'}
    $result=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file.FullName)) -ErrorAction Stop
    if($null -eq $result -or $result.status -isnot [string] -or $result.status -notin @('Current','Available','NotConfigured','Incomplete','Unavailable') -or
       $result.message -isnot [string] -or [string]::IsNullOrWhiteSpace($result.message) -or $result.message.Length -gt 2048 -or
       $result.version -isnot [string] -or $result.releaseUrl -isnot [string]){
        throw 'Update worker returned invalid result metadata.'
    }
    if($result.status -in @('Current','Available','Incomplete')){[void](ConvertTo-ModUpdateVersion $result.version)}
    return $result
}
function Start-ModUpdateCheckWorker([string]$WorkerPath,[string]$ConfigPath='',[string]$VersionPath=''){
    $work=Join-Path ([IO.Path]::GetTempPath()) ('TaeRosterUpdateCheck-'+[Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($work)
    $resultPath=Join-Path $work 'result.json'
    $arguments=@('-ResultPath',$resultPath)
    if($ConfigPath){$arguments+=@('-ConfigPath',$ConfigPath)}
    if($VersionPath){$arguments+=@('-VersionPath',$VersionPath)}
    try{
        $job=Start-ModHiddenScript $WorkerPath $arguments
        return [pscustomobject]@{process=$job.process;stdout=$job.stdout;stderr=$job.stderr;resultPath=$resultPath;work=$work;started=[DateTime]::UtcNow}
    }catch{
        try{[IO.Directory]::Delete($work,$false)}catch{}
        throw
    }
}
function Get-ModUpdateWorkerDiagnostics($Job){
    if($null -eq $Job){return ''}
    $parts=@()
    foreach($stream in @('stderr','stdout')){
        try{
            $path=$Job.$stream
            if($path -and [IO.File]::Exists($path)){
                $file=Get-Item -LiteralPath $path
                if($file.Length -gt 0 -and $file.Length -le 65536){
                    $value=([IO.File]::ReadAllText($path) -replace '[\r\n\t]+',' ').Trim()
                    if($value.Length -gt 600){$value=$value.Substring(0,600)}
                    if($value){$parts+=("$stream"+': '+$value)}
                }
            }
        }catch{}
    }
    return ($parts -join ' | ')
}
function Receive-ModUpdateCheckWorker($Job,[int]$TimeoutSeconds=40){
    if($null -eq $Job){return $null}
    # Prefer the complete, validated response over the unreliable ExitCode
    # property of a detached Windows PowerShell 5.1 Start-Process object.
    if([IO.File]::Exists($Job.resultPath)){return (Read-ModUpdateResultFile $Job.resultPath)}
    if($Job.process.HasExited){
        # Recheck after exit to handle a result published between the two tests.
        [void]$Job.process.WaitForExit(500)
        if([IO.File]::Exists($Job.resultPath)){return (Read-ModUpdateResultFile $Job.resultPath)}
        $detail=Get-ModUpdateWorkerDiagnostics $Job
        if(!$detail){$detail='The background process exited before writing its result.'}
        throw $detail
    }
    if(([DateTime]::UtcNow-$Job.started).TotalSeconds -ge $TimeoutSeconds){
        throw 'The background update check timed out. Check the internet connection and try again.'
    }
    return $null
}
function Stop-ModUpdateCheckWorker($Job){
    if($null -eq $Job){return}
    try{
        # This helper only manages the read-only update-check child.
        if(!$Job.process.HasExited){
            if(!$Job.process.WaitForExit(250)){$Job.process.Kill();[void]$Job.process.WaitForExit(500)}
        }
    }catch{}finally{
        foreach($path in @($Job.stdout,$Job.stderr,$Job.resultPath,($Job.resultPath+'.tmp'))){
            if($path){Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue}
        }
        if($Job.work){try{[IO.Directory]::Delete($Job.work,$false)}catch{}}
        try{$Job.process.Dispose()}catch{}
    }
}
