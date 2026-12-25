# Change only the game-created fullscreen fields before a normal Steam start.
# A failed or unavailable display preference never blocks the normal launch.
function Set-WindowedField([string]$Raw,[string]$Key,[bool]$Required){
    $doc=ConvertFrom-Json -InputObject $Raw
    if($doc.PSObject.Properties.Name -cnotcontains $Key){
        if($Required){throw "Missing $Key in game settings."}
        return $Raw
    }
    $current=$doc.$Key
    if($current -is [bool]){
        if(!$current){return $Raw}
    }elseif($current -is [ValueType] -and $current -isnot [bool] -and ([double]$current -eq 0 -or [double]$current -eq 1)){
        if([double]$current -eq 0){return $Raw}
    }else{throw "Unsupported $Key setting."}
    $pattern='"'+[regex]::Escape($Key)+'"\s*:\s*(?<value>true|1(?:\.0+)?)\s*(?=[,}])'
    $hits=[regex]::Matches($Raw,$pattern)
    if($hits.Count -ne 1){throw "Could not uniquely locate $Key setting."}
    $token=$hits[0].Groups['value']
    $replacement='false'
    if($token.Value -ne 'true'){$replacement='0'+$token.Value.Substring(1)}
    $updated=$Raw.Substring(0,$token.Index)+$replacement+$Raw.Substring($token.Index+$token.Length)
    $check=ConvertFrom-Json -InputObject $updated
    if($check.$Key -is [bool]){
        if($check.$Key){throw "Could not verify $Key setting."}
    }elseif($null -eq $check.$Key -or $check.$Key -isnot [ValueType] -or [double]$check.$Key -ne 0){
        throw "Could not verify $Key setting."
    }
    return $updated
}
function Get-StartupSettings([string]$PreferredPath){
    $targets=@(Get-SettingsTargets)
    $valid=@()
    foreach($entry in $targets){
        if(!(Test-Path -LiteralPath $entry.path -PathType Leaf)){continue}
        try{
            $before=(Get-FileHash -LiteralPath $entry.path -Algorithm SHA256).Hash
            $data=Read-PreservedText $entry.path
            $doc=ConvertFrom-Json -InputObject $data.text
            if($doc.PSObject.Properties.Name -cnotcontains 'version_id' -or $doc.PSObject.Properties.Name -cnotcontains 'difficulty' -or $doc.PSObject.Properties.Name -cnotcontains 'fullscreen'){continue}
            $valid+=[pscustomobject]@{entry=$entry;before=$before;data=$data}
        }catch{Write-ModWarning ('Could not inspect settings for windowed startup: '+$_.Exception.Message)}
    }
    if($PreferredPath){
        $selected=@($valid | Where-Object {[IO.Path]::GetFullPath($_.entry.path) -ieq [IO.Path]::GetFullPath($PreferredPath)})
        if($selected.Count -eq 1){return $selected[0]}
        Show-Note 'The roster-selected settings file is unavailable; windowed startup skipped.'
        return $null
    }
    if($valid.Count -eq 0){Show-Note 'No game-created settings found; first launch uses the game defaults.';return $null}
    if($valid.Count -eq 1){return $valid[0]}
    Show-Page 'Choose Active Settings For Windowed Startup'
    $allowed=@('0')
    for($i=0;$i -lt $valid.Count;$i++){
        $key=[string]($i+1);$allowed+=$key;Show-Option $key $valid[$i].entry.path
    }
    Show-Option '0' 'Skip Windowed Mode'
    $choice=Read-Choice 'Choose active settings (Enter = skip)' $allowed '0'
    if($choice -eq '0'){return $null}
    return $valid[([int]$choice)-1]
}
function Set-BruisersWindowedStartup([string]$GameRoot,[string]$PreferredPath){
    $tmp=$null;$swap=$null;$target=$null
    $script:WindowedSettingsPath=$null
    try{
        $selected=Get-StartupSettings $PreferredPath
        if(!$selected){return}
        if(@(Get-BruisersProcesses $GameRoot).Count -gt 0){throw 'Game reopened before display settings could be changed.'}
        $target=$selected.entry.path;$before=$selected.before
        $raw=$selected.data.text
        $updated=Set-WindowedField $raw 'fullscreen' $true
        $updated=Set-WindowedField $updated 'fullscreenBorderless' $false
        if($updated -ceq $raw){$script:WindowedSettingsPath=$target;Show-OK 'Windowed Mode Already Configured.';return}
        if((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -cne $before){throw 'Settings changed during startup preparation.'}
        $backupDir=Join-Path (Join-Path $GameRoot 'mods\Taes Enhanced Roster') 'backups'
        [void](New-Item -ItemType Directory -Path $backupDir -Force)
        $backup=Join-Path $backupDir ('settings-windowed-'+$selected.entry.tag+'-'+$before+'.json')
        if(!(Test-Path -LiteralPath $backup -PathType Leaf)){[IO.File]::Copy($target,$backup,$false)}
        if((Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -cne $before){throw 'Windowed startup backup failed verification.'}
        $tmp=$target+'.tae-windowed-'+[Guid]::NewGuid().ToString('N')
        [IO.File]::WriteAllText($tmp,$updated,$selected.data.codec)
        if((Read-PreservedText $tmp).text -cne $updated){throw 'Windowed settings preview failed.'}
        $expected=(Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash
        if(@(Get-BruisersProcesses $GameRoot).Count -gt 0){throw 'Game reopened before display settings could be changed.'}
        if((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -cne $before){throw 'Settings changed before display settings could be replaced.'}
        $swap=$target+'.tae-windowed-swap-'+[Guid]::NewGuid().ToString('N')
        [IO.File]::Replace($tmp,$target,$swap)
        if((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -cne $expected){
            throw 'Windowed startup verification failed; pre-change settings backup retained.'
        }
        try{Remove-Item -LiteralPath $swap -Force -ErrorAction Stop;$swap=$null}catch{Write-ModWarning 'Windowed startup swap backup retained.'}
        $script:WindowedSettingsPath=$target
        Show-OK 'Windowed Mode Configured. Other Settings Preserved.'
    }catch{
        Write-ModWarning ('Windowed startup could not be prepared: '+$_.Exception.Message)
        Show-Note 'Continuing with the normal Steam launch and existing game display settings.'
        if($swap -and (Test-Path -LiteralPath $swap -PathType Leaf) -and !(Test-Path -LiteralPath $target)){
            try{[IO.File]::Move($swap,$target);$swap=$null}catch{Write-ModWarning 'Could not restore the settings swap; keep all backups.'}
        }
    }finally{
        if($tmp -and (Test-Path -LiteralPath $tmp)){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
    }
}
function Confirm-WindowedStartupSettings {
    if(!$script:WindowedSettingsPath){return}
    try{
        $doc=ConvertFrom-Json -InputObject (Read-PreservedText $script:WindowedSettingsPath).text
        $off=($doc.PSObject.Properties.Name -ccontains 'fullscreen' -and $null -ne $doc.fullscreen -and $doc.fullscreen -is [ValueType] -and [double]$doc.fullscreen -eq 0)
        $borderlessOff=($doc.PSObject.Properties.Name -cnotcontains 'fullscreenBorderless' -or ($null -ne $doc.fullscreenBorderless -and $doc.fullscreenBorderless -is [ValueType] -and [double]$doc.fullscreenBorderless -eq 0))
        if($off -and $borderlessOff){Write-ModLog 'Saved windowed flags still off after process start (not an in-game display check).'}
        else{Write-ModWarning 'Saved display mode changed during startup; Steam or the game may have overridden windowed mode.'}
    }catch{Write-ModWarning ('Could not confirm saved display flags after startup: '+$_.Exception.Message)}
}
