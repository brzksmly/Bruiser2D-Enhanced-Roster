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
