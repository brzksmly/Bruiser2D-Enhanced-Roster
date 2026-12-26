# Install the two bundled created boxers into a local profile folder once.
# No game settings, active roster, career save, or existing profile is changed.
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
. (Join-Path $PSScriptRoot 'FolderOwnership.ps1')
. (Join-Path $PSScriptRoot 'MigrationCore.ps1')
. (Join-Path $PSScriptRoot 'ActionLock.ps1')

function Initialize-ModStarterBoxers([string]$ModRoot){
    $root=Assert-ModPlainPath $ModRoot
    $marker=Assert-ModPlainPath (Join-Path $root 'starter-boxers-v1.flag')
    $folder=Assert-ModPlainPath (Join-Path $root 'CustomBoxers')
    if(Test-Path -LiteralPath $marker){
        if(!(Test-Path -LiteralPath $marker -PathType Leaf) -or [IO.File]::ReadAllText($marker).Trim() -cne '1'){
            throw 'Starter boxer marker needs attention. Existing profiles were not changed.'
        }
        return [pscustomobject]@{added=@();kept=@();skipped=@();alreadyInitialized=$true}
    }
    if(!(Test-Path -LiteralPath $folder -PathType Container)){throw 'CustomBoxers folder missing; extract the full release.'}
    # Validate all source files and all existing profiles before the first copy.
    # Exact same-name profiles are retained even when they have a different filename.
    $template=Get-CreatorTemplate
    $protected=Get-FolderBaseNames
    $inventory=@(Get-CreatorInventory $folder)
    $byName=@{}
    foreach($entry in $inventory){$byName[[string]$entry.row.nameID]=$true}
    $plan=@()
    foreach($item in @(
        [pscustomobject]@{file='Jake_Paul_Created.json';name='Jake Paul (Created)'},
        [pscustomobject]@{file='Kimbo_Slice_Created.json';name='Kimbo Slice (Created)'}
    )){
        $source=Assert-ModPlainPath (Join-Path (Join-Path $PSScriptRoot 'Examples') $item.file)
        if(!(Test-Path -LiteralPath $source -PathType Leaf)){throw "Bundled starter profile missing: $($item.file)"}
        $digest=Get-ModFileSHA256 $source
        $row=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($source))
        Assert-BoxerPreset $row $template
        if([string]$row.nameID -cne $item.name -or $protected.ContainsKey($item.name) -or $row.PSObject.Properties.Name -contains 'customID'){
            throw "Unexpected starter profile: $($item.file)"
        }
        if((Get-ModFileSHA256 $source) -cne $digest){throw 'Starter profile changed during validation.'}
        $destination=Assert-ModPlainPath (Join-Path $folder $item.file)
        $plan+= [pscustomobject]@{source=$source;destination=$destination;hash=$digest;name=$item.name}
    }
    $added=@();$kept=@();$skipped=@()
    $count=$inventory.Count
    foreach($entry in $plan){
        if($byName.ContainsKey($entry.name)){$kept+=$entry.name;continue}
        if(Test-Path -LiteralPath $entry.destination){$skipped+=($entry.name+' (filename already in use)');continue}
        if($count -ge 200){$skipped+=($entry.name+' (folder at safety cap)');continue}
        # Re-check names before each write, including files externally added
        # during this operation. File.Move in Copy-ModVerifiedFile refuses
        # any existing destination and never replaces a user's file.
        $current=@(Get-CreatorInventory $folder)
        if(@($current | Where-Object {$_.row.nameID -ieq $entry.name}).Count -gt 0){$kept+=$entry.name;continue}
        if($current.Count -ge 200){$skipped+=($entry.name+' (folder at safety cap)');continue}
        Copy-ModVerifiedFile $entry.source $entry.destination $entry.hash
        $added+=$entry.name
        $count++
    }
    # Mark completion only after the copies/skips are verified. On interruption
    # a retry retains the already copied profiles; after completion deliberately
    # deleted boxers aren't silently recreated on each launch/update.
    $temp=Join-Path $root ('.starter-'+[Guid]::NewGuid().ToString('N')+'.tmp')
    try{
        [IO.File]::WriteAllText($temp,'1',(New-Object System.Text.UTF8Encoding($false)))
        [IO.File]::Move($temp,$marker)
    }finally{if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
    return [pscustomobject]@{added=$added;kept=$kept;skipped=$skipped;alreadyInitialized=$false}
}
function Initialize-ModStarterBoxersForGame([string]$GameRoot){
    # Optional data-only startup step, never a reason to prevent normal launch.
    try{
        if(!(Test-Path -LiteralPath (Join-Path $GameRoot 'data.win') -PathType Leaf)){return}
        $root=Join-Path $GameRoot 'mods\Taes Enhanced Roster'
        $versionPath=Join-Path $root 'resources\mod-version.txt'
        if(!(Test-Path -LiteralPath $versionPath -PathType Leaf)){return}
        if([IO.File]::ReadAllText($versionPath).Trim() -cne $script:ModVersion){return}
        $result=Invoke-ModExclusiveAction {Initialize-ModStarterBoxers $root}
        if(!$result.alreadyInitialized){
            $message="Created boxer starters: $($result.added.Count) added, $($result.kept.Count) existing kept, $($result.skipped.Count) skipped. Use Create Boxer > Update Folder or Update & Start to import."
            Write-ModLog $message
            if($result.skipped.Count -gt 0){Write-ModLog ('Skipped: '+($result.skipped -join '; ')) 'WARN'}
            if(!$script:ModGuiEnabled -and !(Get-Command Trace-ModGuiStartup -ErrorAction SilentlyContinue)){Show-Note $message}
        }
    }catch{
        Write-ModLog ('Starter boxers not initialized: '+$_.Exception.Message+'; original profiles retained. Fix the folder or permissions and relaunch.') 'WARN'
        if(!$script:ModGuiEnabled -and !(Get-Command Trace-ModGuiStartup -ErrorAction SilentlyContinue)){Show-Note ('Starter boxers need attention: '+$_.Exception.Message)}
    }
}
