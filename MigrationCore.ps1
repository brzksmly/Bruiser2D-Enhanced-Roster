# File-only operations used by migration and the updater. Never modifies game saves/data.win.
function Assert-ModPlainPath([string]$Path){
    $full=[IO.Path]::GetFullPath($Path)
    $next=$full
    while($next){
        if(Test-Path -LiteralPath $next -ErrorAction Stop){
            $item=Get-Item -LiteralPath $next -Force -ErrorAction Stop
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw "Linked or redirected path is not safe for migration/update: $next"}
        }
        $parent=[IO.Path]::GetDirectoryName($next.TrimEnd([IO.Path]::DirectorySeparatorChar))
        if(!$parent -or $parent -eq $next){break}
        $next=$parent
    }
    return $full
}
function Get-ModFileSHA256([string]$Path){
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToUpperInvariant()
}
function Get-ModPlainTreeFiles([string]$Directory){
    $dir=Assert-ModPlainPath $Directory
    if(!(Test-Path -LiteralPath $dir -PathType Container)){return}
    foreach($item in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction Stop)){
        if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw "Linked path requires manual recovery: $($item.FullName)"}
        if($item.PSIsContainer){Get-ModPlainTreeFiles $item.FullName}
        else{$item}
    }
}
function Copy-ModVerifiedFile([string]$Source,[string]$Destination,[string]$ExpectedHash,[switch]$Replace){
    $src=Assert-ModPlainPath $Source
    $dst=Assert-ModPlainPath $Destination
    if(!(Test-Path -LiteralPath $src -PathType Leaf)){throw "Required source file is missing: $src"}
    if((Get-ModFileSHA256 $src) -cne $ExpectedHash){throw "Source file changed: $src"}
    $dir=Split-Path -Parent $dst
    [void][IO.Directory]::CreateDirectory($dir)
    $temp=Join-Path $dir ('.tae-copy-'+[Guid]::NewGuid().ToString('N')+'.tmp')
    try{
        [IO.File]::Copy($src,$temp,$false)
        if((Get-ModFileSHA256 $temp) -cne $ExpectedHash -or (Get-ModFileSHA256 $src) -cne $ExpectedHash){throw "Copy verification failed: $src"}
        [void](Assert-ModPlainPath $dst)
        if(Test-Path -LiteralPath $dst){
            if(!$Replace -or !(Test-Path -LiteralPath $dst -PathType Leaf)){throw "Destination exists; no overwrite allowed: $dst"}
            # File.Replace requires a backup filename in Windows PowerShell 5.1
            # because $null string coercion may produce an empty path.
            $swapBackup=Join-Path $dir ('.tae-replaced-'+[Guid]::NewGuid().ToString('N')+'.bak')
            [IO.File]::Replace($temp,$dst,$swapBackup)
            if((Get-ModFileSHA256 $dst) -cne $ExpectedHash){throw "Destination verification failed; prior file retained at $swapBackup"}
            try{[IO.File]::Delete($swapBackup)}catch{} # redundant copy only; transaction separately retains original
        }else{[IO.File]::Move($temp,$dst)}
        if((Get-ModFileSHA256 $dst) -cne $ExpectedHash){throw "Destination verification failed: $dst"}
    }finally{if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
}
function New-ModRecoveryDirectory([string]$GameRoot,[ValidateSet('migration','update')][string]$Kind){
    $root=Assert-ModPlainPath (Join-Path $GameRoot 'Taes Enhanced Roster Recovery')
    [void][IO.Directory]::CreateDirectory($root)
    $path=Join-Path $root ($Kind+'-'+[DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    [void][IO.Directory]::CreateDirectory($path)
    return $path
}
function Get-ModMigrationPlan([string]$OldRoot,[string]$NewRoot){
    $old=Assert-ModPlainPath $OldRoot
    $new=Assert-ModPlainPath $NewRoot
    if(!(Test-Path -LiteralPath $old -PathType Container) -or !(Test-Path -LiteralPath $new -PathType Container)){throw 'Both mod directories must be present.'}
    $plan=@{}
    $conflicts=New-Object 'System.Collections.Generic.List[string]'
    $critical=New-Object 'System.Collections.Generic.List[string]'
    $items=New-Object 'System.Collections.Generic.List[object]'
    foreach($name in @('CustomBoxers','backups','logs')){
        $dir=Join-Path $old $name
        if(Test-Path -LiteralPath $dir){
            if(!(Test-Path -LiteralPath $dir -PathType Container)){throw "Expected a directory: $dir"}
            foreach($item in @(Get-ModPlainTreeFiles $dir)){
                $relative=$item.FullName.Substring($old.Length+1)
                $items.Add([pscustomobject]@{source=$item.FullName;relative=$relative})
            }
        }
    }
    foreach($name in @('install-state.json','updates-disabled.flag','updates-auto-install.flag','update-last-attempt.txt')){
        $file=Join-Path $old $name
        if(Test-Path -LiteralPath $file){
            if(!(Test-Path -LiteralPath $file -PathType Leaf)){throw "Expected a file: $file"}
            $relative=$name
            if($name -eq 'install-state.json'){$relative='backups\install-state.json'}
            $items.Add([pscustomobject]@{source=$file;relative=$relative})
        }
    }
    # An old root state and a new canonical state cannot silently disagree.
    $activeState=Join-Path $new 'install-state.json'
    $canonicalState=Join-Path $new 'backups\install-state.json'
    foreach($path in @($activeState,$canonicalState)){[void](Assert-ModPlainPath $path)}
    if((Test-Path -LiteralPath $activeState -PathType Leaf) -and (Test-Path -LiteralPath $canonicalState -PathType Leaf)){
        if((Get-ModFileSHA256 $activeState) -cne (Get-ModFileSHA256 $canonicalState)){$critical.Add('install-state.json (active root and backup records differ)')}
    }
    foreach($item in $items){
        $relative=[string]$item.relative
        $hash=Get-ModFileSHA256 $item.source
        if($plan.ContainsKey($relative)){
            if($plan[$relative].hash -cne $hash){$critical.Add($relative+' (two legacy records differ)')}
            continue
        }
        $dest=Assert-ModPlainPath (Join-Path $new $relative)
        $record=[pscustomobject]@{relative=$relative;source=[string]$item.source;destination=$dest;hash=$hash;copy=$true}
        if($relative -ieq 'backups\install-state.json' -and (Test-Path -LiteralPath $activeState -PathType Leaf)){
            if((Get-ModFileSHA256 $activeState) -cne $hash){$critical.Add($relative+' (active root install state differs)')}
        }
        if(Test-Path -LiteralPath $dest){
            if(!(Test-Path -LiteralPath $dest -PathType Leaf)){throw "File/directory collision: $relative"}
            $record.copy=$false
            if((Get-ModFileSHA256 $dest) -cne $hash){
                if($relative -match '^backups\\'){$critical.Add($relative)}
                else{$conflicts.Add($relative)}
            }
        }
        $plan[$relative]=$record
    }
    if($critical.Count -gt 0){
        $detail=(@($critical | Select-Object -First 8) -join '; ')
        throw "Migration paused: differing recovery records ($detail). Both folders are intact. Back up both and resolve conflicting records with support before using roster/cheat recovery."
    }
    return [pscustomobject]@{files=@($plan.Values | Sort-Object relative);conflicts=@($conflicts.ToArray())}
}
function Invoke-ModLegacyMigration([string]$GameRoot,[scriptblock]$AssertClosed){
    $game=Assert-ModPlainPath $GameRoot
    $old=Join-Path $game 'mods\TaeRosterMod'
    $new=Join-Path $game 'mods\Taes Enhanced Roster'
    if(!(Test-Path -LiteralPath $old)){return $null}
    if(!(Test-Path -LiteralPath (Join-Path $new 'resources\mod-version.txt') -PathType Leaf)){throw 'The new mod must be fully extracted before migration.'}
    [void](& $AssertClosed)
    # Preflight both trees for links, then hash only the data that will be copied.
    foreach($ignored in @(Get-ModPlainTreeFiles $old)){ }
    [void](Assert-ModPlainPath $new)
    $plan=Get-ModMigrationPlan $old $new
    $recovery=New-ModRecoveryDirectory $game 'migration'
    $archive=Join-Path $recovery 'TaeRosterMod'
    $manifest=[pscustomobject]@{format=1;source=$old;active=$new;archive=$archive;conflicts=@($plan.conflicts);files=@($plan.files | Select-Object relative,hash,copy)}
    [IO.File]::WriteAllText((Join-Path $recovery 'migration-plan.json'),($manifest | ConvertTo-Json -Depth 6))
    $copied=0
    foreach($entry in $plan.files){
        if($entry.copy){
            [void](& $AssertClosed)
            Copy-ModVerifiedFile $entry.source $entry.destination $entry.hash
            $copied++
        }
    }
    foreach($entry in $plan.files){
        if((Get-ModFileSHA256 $entry.source) -cne $entry.hash){throw 'Legacy files changed during migration. Both folders were retained.'}
        if($entry.relative -notin $plan.conflicts -and (Get-ModFileSHA256 $entry.destination) -cne $entry.hash){throw 'Migrated file verification failed. Legacy folder was retained.'}
    }
    [void](& $AssertClosed)
    # Rename only after verifying every copy. The complete old directory,
    # including conflicting profiles, logs and old resources, remains recoverable.
    [IO.Directory]::Move($old,$archive)
    return [pscustomobject]@{archive=$archive;copied=$copied;conflicts=@($plan.conflicts);recovery=$recovery}
}
