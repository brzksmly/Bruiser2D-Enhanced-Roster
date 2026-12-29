# Verified GitHub release downloads and transactional install of launcher-owned files only.
# Requires UpdateCore.ps1 and MigrationCore.ps1. No game binaries or save edits.
function Get-ModReleaseSha256([string]$ChecksumPath,[string]$AssetName){
    $text=[IO.File]::ReadAllText($ChecksumPath)
    $match=[regex]::Match($text,'\A([A-Fa-f0-9]{64})[ \t]+\*?'+[regex]::Escape($AssetName)+'(?:\r?\n)?\z')
    if(!$match.Success){throw 'The release checksum does not match the expected asset name.'}
    return $match.Groups[1].Value.ToUpperInvariant()
}
function Save-ModGitHubAsset([uri]$Uri,[string]$Destination,[long]$MaximumBytes){
    # Manual, restricted HTTPS redirects. No credentials, local URLs or execution.
    $allowed=@('github.com','release-assets.githubusercontent.com','objects.githubusercontent.com','github-releases.githubusercontent.com')
    $stream=$null
    $response=$null
    $output=$null
    $watch=[Diagnostics.Stopwatch]::StartNew()
    try{
        for($i=0;$i -lt 6;$i++){
            if(!$Uri.IsAbsoluteUri -or $Uri.Scheme -cne 'https' -or $Uri.Host -notin $allowed -or !$Uri.IsDefaultPort -or $Uri.UserInfo){throw 'Unsafe release download address.'}
            $request=[Net.HttpWebRequest]::Create($Uri)
            $request.AllowAutoRedirect=$false
            $request.Method='GET';$request.UserAgent='Taes-Enhanced-Roster'
            $request.Timeout=20000;$request.ReadWriteTimeout=20000
            $response=$request.GetResponse()
            $status=[int]$response.StatusCode
            if($status -in @(301,302,303,307,308)){
                $location=$response.Headers['Location']
                $response.Dispose();$response=$null
                if(!$location){throw 'Release redirect missing location.'}
                $Uri=[uri]::new($Uri,$location)
                continue
            }
            if($status -ne 200 -or $response.ContentLength -gt $MaximumBytes){throw 'Unexpected or oversized release response.'}
            $stream=$response.GetResponseStream()
            $output=[IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            $buffer=New-Object byte[] 65536
            $total=[long]0
            while(($count=$stream.Read($buffer,0,$buffer.Length)) -gt 0){
                $total+=$count
                if($total -gt $MaximumBytes -or $watch.Elapsed.TotalSeconds -gt 90){throw 'Release download exceeded its size or time limit.'}
                $output.Write($buffer,0,$count)
            }
            if($total -le 0 -or ($response.ContentLength -ge 0 -and $total -ne $response.ContentLength)){throw 'Release download was incomplete.'}
            return $total
        }
        throw 'Too many release redirects.'
    }finally{
        if($null -ne $output){$output.Dispose()}
        if($null -ne $stream){$stream.Dispose()}
        if($null -ne $response){$response.Dispose()}
    }
}
function Test-ModReleaseRelativePath([string]$Relative){
    if(!$Relative -or $Relative.Contains('\') -or $Relative.Length -gt 220){return $false}
    $parts=$Relative.Split('/')
    foreach($part in $parts){
        if($part -cnotmatch '^[A-Za-z0-9_][A-Za-z0-9_ .-]*$' -or $part.EndsWith('.') -or $part.EndsWith(' ') -or ($part.Split('.')[0] -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$')){return $false}
    }
    if($Relative -cin @('Enhanced Roster.bat','README.txt','CustomBoxers/How to add boxers.txt')){return $true}
    if($parts.Count -eq 2 -and $parts[0] -ceq 'resources' -and [IO.Path]::GetExtension($parts[1]).ToLowerInvariant() -in @('.ps1','.psm1','.bat','.json','.txt','.cs','.png','.ico')){return $true}
    if($parts.Count -eq 3 -and $parts[0] -ceq 'resources' -and $parts[1] -ceq 'Examples' -and [IO.Path]::GetExtension($parts[2]).ToLowerInvariant() -eq '.json'){return $true}
    return $false
}
function Expand-ModVerifiedRelease([string]$Archive,[string]$Stage,[string]$Version,[string]$Repository){
    [void](ConvertTo-ModUpdateVersion $Version)
    if(!(Test-ModUpdateRepository $Repository)){throw 'Invalid update repository.'}
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $root=Assert-ModPlainPath $Stage
    if(Test-Path -LiteralPath $root){throw 'Update staging directory already exists.'}
    [void][IO.Directory]::CreateDirectory($root)
    $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
    $prefix='mods/Taes Enhanced Roster/'
    $seen=@{};$records=New-Object 'System.Collections.Generic.List[object]'
    $total=[long]0
    try{
        if($zip.Entries.Count -gt 512){throw 'Unexpected number of ZIP entries.'}
        foreach($entry in $zip.Entries){
            $name=[string]$entry.FullName
            if(!$name.StartsWith($prefix,[StringComparison]::Ordinal)){throw "Unexpected ZIP path: $name"}
            $relative=$name.Substring($prefix.Length)
            if(!(Test-ModReleaseRelativePath $relative)){throw "Unsafe or non-launcher ZIP path: $relative"}
            if($seen.ContainsKey($relative)){throw "Duplicate ZIP path: $relative"}
            $seen[$relative]=$true
            # Unix symlink/file-type and Windows reparse bits, including malicious ZIP names.
            $unixType=($entry.ExternalAttributes -shr 16) -band 0xF000
            if(($unixType -ne 0 -and $unixType -ne 0x8000) -or ($entry.ExternalAttributes -band 0x400) -ne 0){throw 'Linked or nonregular ZIP entry.'}
            $total+=$entry.Length
            if($entry.Length -gt 16777216 -or $total -gt 67108864){throw 'Unpacked update exceeds the permitted size.'}
            $target=Join-Path $root ($relative.Replace('/','\'))
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
            $inputStream=$entry.Open()
            try{
                $output=[IO.File]::Open($target,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                try{
                    $buffer=New-Object byte[] 65536
                    $written=[long]0
                    while(($read=$inputStream.Read($buffer,0,$buffer.Length)) -gt 0){
                        $written+=$read
                        if($written -gt $entry.Length -or $written -gt 16777216){throw 'ZIP entry expanded beyond its declared size.'}
                        $output.Write($buffer,0,$read)
                    }
                    if($written -ne $entry.Length){throw 'Incomplete ZIP entry.'}
                }finally{$output.Dispose()}
            }finally{$inputStream.Dispose()}
            $records.Add([pscustomobject]@{relative=$relative;path=$target;hash=(Get-ModFileSHA256 $target)})
        }
    }finally{$zip.Dispose()}
    $required=@(
        'Enhanced Roster.bat',
        'README.txt',
        'CustomBoxers/How to add boxers.txt',
        'resources/GuiBootstrap.ps1',
        'resources/GuiLauncher.ps1',
        'resources/GuiTheme.ps1',
        'resources/GuiProcess.ps1',
        'resources/GuiDialogs.ps1',
        'resources/SetupUI.ps1',
        'resources/SessionLog.ps1',
        'resources/GameControl.ps1',
        'resources/WindowedStartup.ps1',
        'resources/BoxerFolder.ps1',
        'resources/BoxerCreatorCore.ps1',
        'resources/StarterBoxers.ps1',
        'resources/Examples/Jake_Paul_Created.json',
        'resources/Examples/Kimbo_Slice_Created.json',
        'resources/BoxerCreatorCmd.ps1',
        'resources/BoxerCreator.ps1',
        'resources/BoxerCreatorInline.psm1',
        'resources/FolderOwnership.ps1',
        'resources/CheatCore.ps1',
        'resources/CareerTools.ps1',
        'resources/FightWatch.ps1',
        'resources/CheatsTab.ps1',
        'resources/LauncherAsk.ps1',
        'resources/GameBackup.ps1',
        'resources/HolidayCore.ps1',
        'resources/HolidayTab.ps1',
        'resources/HolidayPatch.cs',
        'resources/HolidayPack.txt',
        'resources/Examples/Santa_Claus.json',
        'resources/Examples/The_Grinch.json',
        'resources/Cheats.ps1',
        'resources/Launcher.ps1',
        'resources/ActionLock.ps1',
        'resources/RosterMod.ps1',
        'resources/CustomRoster.ps1',
        'resources/CareerMod.ps1',
        'resources/CareerUndo.ps1',
        'resources/RosterRecovery.ps1',
        'resources/FolderLaunchReceipt.ps1',
        'resources/ExperimentalReload.ps1',
        'resources/RepairRoster.ps1',
        'resources/AdaptivePatch.cs',
        'resources/creator-template.json',
        'resources/creator-guide.json',
        'resources/known-build.json',
        'resources/roster-names.json',
        'resources/Tae_Real_Boxers_60.json',
        'resources/career-roster-default.json',
        'resources/elite-fighters.json',
        'resources/career-identities.json',
        'resources/UpdateCore.ps1',
        'resources/UpdateCheck.ps1',
        'resources/UpdateInstallCore.ps1',
        'resources/UpdateInstaller.ps1',
        'resources/MigrationCore.ps1',
        'resources/update-config.json',
        'resources/mod-version.txt'
    )
    foreach($name in $required){if(!$seen.ContainsKey($name)){throw "Required release file missing: $name"}}
    $actual=([IO.File]::ReadAllText((Join-Path $root 'resources\mod-version.txt'))).Trim()
    if($actual -cne $Version){throw 'The package version does not match its GitHub release.'}
    $config=Get-ModUpdateConfiguration (Join-Path $root 'resources\update-config.json')
    if($config.repository -cne $Repository){throw 'The downloaded package points at a different GitHub repository.'}
    foreach($record in $records){
        $ext=[IO.Path]::GetExtension($record.path)
        if($ext -in @('.ps1','.psm1')){
            $tokens=$null;$errors=$null
            [void][System.Management.Automation.Language.Parser]::ParseFile($record.path,[ref]$tokens,[ref]$errors)
            if(@($errors).Count -gt 0){throw "Downloaded script has a syntax error: $($record.relative)"}
        }elseif($ext -eq '.json'){[void](ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($record.path)))}
    }
    return @($records.ToArray())
}
function Install-ModStagedRelease([string]$ModRoot,[string]$Recovery,$Records,[scriptblock]$AssertClosed){
    $root=Assert-ModPlainPath $ModRoot
    $recoveryRoot=Assert-ModPlainPath $Recovery
    if(!(Test-Path -LiteralPath (Join-Path $root 'resources\mod-version.txt') -PathType Leaf)){throw 'Target mod installation is missing.'}
    $marker=Join-Path $root 'update-transaction.json'
    if(Test-Path -LiteralPath $marker){throw 'A previous update transaction needs recovery. No files changed.'}
    $backupRoot=Join-Path $recoveryRoot 'previous-files'
    [void][IO.Directory]::CreateDirectory($backupRoot)
    $plan=New-Object 'System.Collections.Generic.List[object]'
    $seen=@{}
    # Validate current paths and copy every replaced launcher file before any writes.
    foreach($record in $Records){
        $relative=[string]$record.relative
        if(!(Test-ModReleaseRelativePath $relative) -or $seen.ContainsKey($relative)){throw "Unsafe or duplicate staged path: $relative"}
        $seen[$relative]=$true
        $dst=Assert-ModPlainPath (Join-Path $root ($relative.Replace('/','\')))
        $backup=Assert-ModPlainPath (Join-Path $backupRoot ($relative.Replace('/','\')))
        $oldHash=''
        $exists=Test-Path -LiteralPath $dst
        if($exists){
            if(!(Test-Path -LiteralPath $dst -PathType Leaf)){throw "File/directory conflict: $relative"}
            $oldHash=Get-ModFileSHA256 $dst
            Copy-ModVerifiedFile $dst $backup $oldHash
        }
        $plan.Add([pscustomobject]@{relative=$relative;source=[string]$record.path;destination=$dst;backup=$backup;existed=[bool]$exists;oldHash=$oldHash;newHash=[string]$record.hash})
    }
    if(!$seen.ContainsKey('resources/mod-version.txt')){throw 'Staged update has no version marker.'}
    # Version last. All old files and an explicit recovery plan remain on disk.
    $ordered=@($plan | Sort-Object @{Expression={if($_.relative -ceq 'resources/mod-version.txt'){1}else{0}}},relative)
    $journal=[pscustomobject]@{format=1;root=$root;recovery=$recoveryRoot;files=@($ordered | Select-Object relative,existed,oldHash,newHash)}
    $journalPath=Join-Path $recoveryRoot 'update-plan.json'
    [IO.File]::WriteAllText($journalPath,($journal | ConvertTo-Json -Depth 6))
    [void](& $AssertClosed)
    $markerStream=[IO.File]::Open($marker,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{
        $bytes=[Text.Encoding]::UTF8.GetBytes($journalPath)
        $markerStream.Write($bytes,0,$bytes.Length)
    }finally{$markerStream.Dispose()}
    $touched=New-Object 'System.Collections.Generic.List[object]'
    try{
        foreach($entry in $ordered){
            [void](& $AssertClosed)
            if($entry.existed){
                if(!(Test-Path -LiteralPath $entry.destination -PathType Leaf) -or (Get-ModFileSHA256 $entry.destination) -cne $entry.oldHash){throw "Installed file changed during update: $($entry.relative)"}
            }elseif(Test-Path -LiteralPath $entry.destination){throw "New path appeared during update: $($entry.relative)"}
            $touched.Add($entry)
            Copy-ModVerifiedFile $entry.source $entry.destination $entry.newHash -Replace:$entry.existed
        }
        foreach($entry in $ordered){if((Get-ModFileSHA256 $entry.destination) -cne $entry.newHash){throw 'Final update verification failed.'}}
        [IO.File]::Delete($marker)
    }catch{
        $failure=$_.Exception.Message
        $rollbackErrors=New-Object 'System.Collections.Generic.List[string]'
        for($i=$touched.Count-1;$i -ge 0;$i--){
            $entry=$touched[$i]
            try{
                [void](Assert-ModPlainPath $entry.destination)
                $now=''
                if(Test-Path -LiteralPath $entry.destination -PathType Leaf){$now=Get-ModFileSHA256 $entry.destination}
                if($entry.existed){
                    if($now -eq $entry.oldHash){continue}
                    if($now -and $now -cne $entry.newHash){throw 'Unexpected destination content; retained for manual recovery.'}
                    Copy-ModVerifiedFile $entry.backup $entry.destination $entry.oldHash -Replace:([bool]$now)
                }elseif($now -ceq $entry.newHash){[IO.File]::Delete($entry.destination)}
                elseif($now -or (Test-Path -LiteralPath $entry.destination)){throw 'Unexpected new file; retained for manual recovery.'}
            }catch{$rollbackErrors.Add($entry.relative+': '+$_.Exception.Message)}
        }
        if($rollbackErrors.Count -eq 0){
            [IO.File]::Delete($marker)
            throw "Update stopped and previous launcher files were restored. $failure Recovery: $recoveryRoot"
        }
        throw "Update stopped. Automatic rollback needs attention: $($rollbackErrors -join '; '). Do not delete the transaction marker. Recovery: $recoveryRoot"
    }
}
