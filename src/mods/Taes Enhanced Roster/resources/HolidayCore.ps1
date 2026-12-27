# Holiday Pack rules shared by the launcher, the roster installer and the game start.
# The pack is part of the game's own data.win. Green skin (6) only works while it is there;
# the normal game crashes on it, so it is set and cleared here and is never a creator choice.
$script:ModPackSize=525029322
$script:ModOldPackSizes=@(525008202,525023946)
$script:ModPackGreen=6
function Test-ModPackInGame([string]$GameRoot){
    # No other supported data.win has these sizes. Installs and removals check the full hash.
    $live=Join-Path $GameRoot 'data.win'
    return ((Test-Path -LiteralPath $live -PathType Leaf) -and (Get-Item -LiteralPath $live).Length -in (@($script:ModPackSize)+$script:ModOldPackSizes))
}
# What the launcher tells the player before an install.
function Get-ModPackState([string]$Hash,$Known){
    if($Hash -ceq $Known.holidayPatchedSHA256){return 'Installed'}
    if($Hash -in @($Known.holidayPreviousSHA256)){return 'OldPack'}
    if($Hash -ceq $Known.holidayBrokenSHA256){return 'BrokenPack'}
    if($Hash -ceq $Known.patchedSHA256){return 'Ready'}
    if($Hash -ceq $Known.originalSHA256){return 'NoRoster'}
    if($Hash -in @($Known.legacyPatchedSHA256,$Known.previousPatchedSHA256,$Known.previousNativePatchedSHA256,$Known.previousEditorPatchedSHA256)){return 'OldRoster'}
    return 'Unsupported'
}
# Folder profiles keep a normal tone. While the pack is in the game, the Grinch loads green.
function Set-ModPackProfileLook([string]$GameRoot,$Profiles){
    if(!(Test-ModPackInGame $GameRoot)){return}
    foreach($entry in @($Profiles)){if([string]$entry.row.nameID -match 'grinch'){$entry.row.skinCol=$script:ModPackGreen}}
}
function Get-ModPackSkinText([string]$Raw,[bool]$Green){
    $quote='\\?"'
    if($Green){
        return [regex]::Replace($Raw,'\{[^{}]*'+$quote+'nameID'+$quote+'\s*:\s*'+$quote+'[^"\\]*grinch[^{}]*\}',{
            param($m) [regex]::Replace($m.Value,'(skinCol\\?"\s*:\s*)[0-5](?=(?:\.0+)?\s*[,}\r\n])','${1}6')},'IgnoreCase')
    }
    return [regex]::Replace($Raw,'(skinCol\\?"\s*:\s*)6(?=(?:\.0+)?\s*[,}\r\n])','${1}1')
}
# Boxers made before v0.6.10 were saved with rank 199. The game's ladders end at 60.
function Get-ModSavedRankText([string]$Raw){
    return [regex]::Replace($Raw,'((?<![A-Za-z])ranking(?:BK)?\\?"\s*:\s*)(?:6[1-9]|[7-9][0-9]|[1-9][0-9]{2,})(?=(?:\.0+)?\s*[,}\r\n])','${1}60')
}
function Set-ModPackSkin([string]$GameRoot,[bool]$Green){
    if([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)){return}
    $base=Join-Path $env:LOCALAPPDATA 'new_boxing_game_0_1'
    # Green is added to the saved roster only. It is cleared from every save, because any of them could crash the game.
    $filter='*.json';if($Green){$filter='settings.json'}
    foreach($folder in @($base,(Join-Path $base 'savedata'))){
        if(!(Test-Path -LiteralPath $folder -PathType Container)){continue}
        foreach($file in @(Get-ChildItem -LiteralPath $folder -File -Filter $filter)){
            if(!$file.Name.EndsWith('.json',[StringComparison]::OrdinalIgnoreCase)){continue}
            $bytes=[IO.File]::ReadAllBytes($file.FullName)
            $bom=($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)
            $codec=[Text.UTF8Encoding]::new($bom,$true)
            $skip=0;if($bom){$skip=3}
            $old=$codec.GetString($bytes,$skip,$bytes.Length-$skip)
            $new=Get-ModPackSkinText $old $Green;$skinChanged=($new -cne $old);$rankChanged=$false
            if($file.Name -ieq 'settings.json'){$ranked=Get-ModSavedRankText $new;$rankChanged=($ranked -cne $new);$new=$ranked}
            if($new -ceq $old){continue}
            [void](ConvertFrom-Json -InputObject $new)
            $backups=Join-Path $GameRoot 'mods\Taes Enhanced Roster\backups'
            [void](New-Item -ItemType Directory -Path $backups -Force)
            Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $backups ('before-holiday-skin-'+(Split-Path -Leaf $folder)+'-'+$file.Name)) -Force
            $temp=$file.FullName+'.tae-skin-'+[Guid]::NewGuid().ToString('N')
            try{
                [IO.File]::WriteAllText($temp,$new,$codec)
                [IO.File]::Replace($temp,$file.FullName,[NullString]::Value)
            }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
            $tone='normal';if($Green){$tone='green'}
            if($skinChanged){Write-ModLog ('Holiday Pack: Grinch skin set to '+$tone+' in '+$file.Name+'.')}
            if($rankChanged){Write-ModLog ('Saved boxers: ladder rank corrected in '+$file.Name+'.')}
        }
    }
}
# Before the game starts, and when the launcher opens. Covers a Steam update that removed the pack.
function Sync-ModPackSkin([string]$GameRoot){
    try{
        if(@(Get-BruisersProcesses $GameRoot).Count -gt 0){return}
        Set-ModPackSkin $GameRoot (Test-ModPackInGame $GameRoot)
    }catch{Write-ModLog ('Holiday Pack skin check: '+$_.Exception.Message) 'WARN'}
}
