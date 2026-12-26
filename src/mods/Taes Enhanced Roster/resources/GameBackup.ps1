# One clean copy of the original data.win, kept beside data.win in the game folder.
# It is never edited: every install and restore checks it first and only copies from it.
$script:ModBackupName='data.win.original-backup'
function Get-ModGameFileHash([string]$Path){return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()}
function Get-ModOldBackupPaths([string]$GameRoot,[string]$Hash){
    # Places used by v0.6.4 and earlier.
    Join-Path $GameRoot 'data.win.tae-realnames-original.bak'
    Join-Path (Join-Path $GameRoot 'mods\Taes Enhanced Roster\backups') ($Hash+'.win')
}
function Find-ModOriginalBackup([string]$GameRoot,[string]$Hash){
    if($Hash -notmatch '^[A-F0-9]{64}$'){throw 'Invalid original game backup ID.'}
    foreach($path in @((Join-Path $GameRoot $script:ModBackupName))+@(Get-ModOldBackupPaths $GameRoot $Hash)){
        if((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-ModGameFileHash $path) -ceq $Hash){return $path}
    }
    return $null
}
# Makes sure the verified backup is in the game folder and returns its path.
# Source is used only when no backup exists yet, and only if it is the original file.
function Save-ModOriginalBackup([string]$GameRoot,[string]$Hash,[string]$Source=''){
    $target=Join-Path $GameRoot $script:ModBackupName
    $found=Find-ModOriginalBackup $GameRoot $Hash
    if($found -ne $target){
        if(!$found -and (!$Source -or (Get-ModGameFileHash $Source) -cne $Hash)){return $null}
        if(Test-Path -LiteralPath $target){
            # A backup from another game version. Set it aside; never overwrite it with a different file.
            $old=$target+'.old'
            if(Test-Path -LiteralPath $old){$old=$target+'.'+(Get-Date).ToString('yyyyMMdd-HHmmss')+'.old'}
            [IO.File]::Move($target,$old)
            Write-ModLog ('Backup from another game version kept as '+[IO.Path]::GetFileName($old))
        }
        if($found){[IO.File]::Move($found,$target)}
        else{
            $temp=$target+'.tmp-'+[Guid]::NewGuid().ToString('N')
            try{
                [IO.File]::Copy($Source,$temp,$false)
                if((Get-ModGameFileHash $temp) -cne $Hash){throw 'The backup copy did not pass its check. Nothing was replaced.'}
                [IO.File]::Move($temp,$target)
            }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
        }
        Write-ModLog ('Original game backup: '+$script:ModBackupName+' in the game folder.')
    }
    # The checked backup is in place, so an identical older copy is no longer needed.
    foreach($path in @(Get-ModOldBackupPaths $GameRoot $Hash)){
        if((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-ModGameFileHash $path) -ceq $Hash){Remove-Item -LiteralPath $path -Force}
    }
    return $target
}
# Launcher startup: move the backup made by v0.6.4 or earlier out of the mod folder.
# A rename on the same drive, so it is instant. The file is checked again before any use.
function Move-ModOldBackup([string]$GameRoot){
    $known=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json')))
    $target=Join-Path $GameRoot $script:ModBackupName
    if(!(Test-Path -LiteralPath (Join-Path $GameRoot 'data.win') -PathType Leaf) -or (Test-Path -LiteralPath $target)){return}
    foreach($path in @(Get-ModOldBackupPaths $GameRoot $known.originalSHA256)){
        if((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-Item -LiteralPath $path).Length -eq $known.size){
            [IO.File]::Move($path,$target)
            Write-ModLog ('Original game backup moved to the game folder as '+$script:ModBackupName+'.')
            return
        }
    }
}
