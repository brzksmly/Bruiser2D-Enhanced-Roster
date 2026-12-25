$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
function Hash([string]$Path){(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()}
function AssertGameClosed([string]$Root){
    if(!(Test-Path -LiteralPath (Join-Path $Root 'data.win') -PathType Leaf)){throw 'Original game folder could not be verified.'}
    $gameExes=@(Get-ChildItem -LiteralPath $Root -Filter '*.exe' -File | ForEach-Object {$_.FullName})
    foreach($proc in (Get-Process -ErrorAction SilentlyContinue)){
        $procPath=$null;try{$procPath=$proc.Path}catch{}
        if($procPath -and $gameExes -contains $procPath){throw 'Bruisers is still running. Close it before uninstalling.'}
    }
}
try{
    Show-Page 'Uninstall Career Roster'
    Show-Note 'Only unchanged enhanced saves installed by v0.2.5 or later can be reverted automatically.'
    Show-Note 'Progressed or edited careers stay intact. No career is deleted.'
    $backupDir=Join-Path $script:ModRoot 'backups\career'
    $eligible=@();$seen=@{};$skipped=0
    if(Test-Path -LiteralPath $backupDir -PathType Container){
        foreach($journal in @(Get-ChildItem -LiteralPath $backupDir -Filter 'undo-*.json' -File | Sort-Object LastWriteTime -Descending)){
            try{
                $rec=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($journal.FullName))
                if($rec.format -ne 1 -or [string]$rec.originalSHA256 -cnotmatch '^[A-F0-9]{64}$' -or [string]$rec.convertedSHA256 -cnotmatch '^[A-F0-9]{64}$'){$skipped++;continue}
                $savePath=[IO.Path]::GetFullPath([string]$rec.path)
                $gameRoot=[IO.Path]::GetFullPath([string]$rec.gameRoot)
                if([IO.Path]::GetFileName($savePath) -notmatch '^slot_[0-9]+\.json$' -or $seen.ContainsKey($savePath)){continue}
                $backup=Join-Path $backupDir ($rec.originalSHA256+'.json')
                if(!(Test-Path -LiteralPath $savePath -PathType Leaf)){$skipped++;continue}
                $current=Hash $savePath
                if($current -eq $rec.originalSHA256){continue}
                if($current -ne $rec.convertedSHA256 -or !(Test-Path -LiteralPath $backup -PathType Leaf) -or (Hash $backup) -ne $rec.originalSHA256){$skipped++;continue}
                if(!(Test-Path -LiteralPath (Join-Path $gameRoot 'data.win') -PathType Leaf)){$skipped++;continue}
                $seen[$savePath]=$true
                $eligible+=[pscustomobject]@{path=$savePath;gameRoot=$gameRoot;backup=$backup;oldHash=[string]$rec.originalSHA256;newHash=[string]$rec.convertedSHA256;player=[string]$rec.player}
            }catch{$skipped++}
        }
    }
    if($skipped -gt 0){Show-Note 'Changed, missing, or unverifiable recorded saves are not eligible for automatic restore.'}
    if($eligible.Count -eq 0){
        Show-Note 'No unchanged tracked career can be restored. Older mods, progressed saves and missing backups are not modified.'
        Show-Note 'You can still restore the default game roster separately, or create a new default career.'
        exit 2
    }
    $choices=@('0')
    for($i=0;$i -lt $eligible.Count;$i++){
        $key=[string]($i+1);$choices+=$key
        $entry=$eligible[$i]
        Show-Option $key ([IO.Path]::GetFileName($entry.path)+' - '+$entry.player) $entry.path
    }
    Show-Option '0' 'Cancel'
    $choice=Read-Choice 'Choose a career to restore (Enter = cancel)' $choices '0'
    if($choice -eq '0'){exit 3}
    $entry=$eligible[([int]$choice)-1]
    Show-Note ('Selected: '+[IO.Path]::GetFileName($entry.path))
    $ok=Read-Choice 'Restore the exact pre-mod career save? (Y/N, Enter = N)' @('Y','N') 'N'
    if($ok -ne 'Y'){Show-Note 'Career unchanged.';exit 3}
    AssertGameClosed $entry.gameRoot
    if((Hash $entry.path) -ne $entry.newHash -or (Hash $entry.backup) -ne $entry.oldHash){throw 'Career or original backup changed. No restore performed.'}
    # Retain the converted save too; replace from verified original on the same drive.
    $enhancedBackup=Join-Path $backupDir ($entry.newHash+'.converted.json')
    if(!(Test-Path -LiteralPath $enhancedBackup -PathType Leaf)){[IO.File]::Copy($entry.path,$enhancedBackup,$false)}
    if((Hash $enhancedBackup) -ne $entry.newHash){throw 'Enhanced recovery backup could not be verified.'}
    $tmp=$entry.path+'.tae-undo-'+[Guid]::NewGuid().ToString('N')
    $swap=$entry.path+'.tae-undo-swap-'+[Guid]::NewGuid().ToString('N')
    try{
        [IO.File]::Copy($entry.backup,$tmp,$false)
        AssertGameClosed $entry.gameRoot
        if((Hash $tmp) -ne $entry.oldHash -or (Hash $entry.path) -ne $entry.newHash){throw 'Final restore verification failed; save unchanged.'}
        try{[IO.File]::Replace($tmp,$entry.path,$swap)}
        catch{
            if(!(Test-Path -LiteralPath $entry.path) -and (Test-Path -LiteralPath $swap)){[IO.File]::Move($swap,$entry.path)}
            throw
        }
        if((Hash $entry.path) -ne $entry.oldHash){throw 'Unexpected restore verification error. Keep all backups.'}
        if(Test-Path -LiteralPath $swap){try{Remove-Item -LiteralPath $swap -Force}catch{Write-Warning 'Swap backup retained.'}}
        Show-OK 'Original career roster restored successfully.'
        Show-Note 'The pre-mod career has been restored exactly. Both backups were retained.'
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
    exit 0
}catch{
    Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red
    exit 1
}
