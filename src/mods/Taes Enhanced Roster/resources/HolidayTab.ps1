# Custom Roster++ page. The install and removal run through Launcher.ps1 like every other action.
$customPlus=New-ModLauncherTab 'CustomPlus' 'Custom Roster++' 'Special fighters with looks the boxer editor can''t make.'
$packCard=New-Object System.Windows.Forms.Panel
$packCard.BackColor=$script:ModGuiSurface;$packCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $customPlus $packCard 0 83 674 268 $tl
function Add-ModPackText($Card,[string]$Text,[int]$Size,[int]$X,[int]$Y,[int]$W,[int]$H,[switch]$Bold,[switch]$Muted){
    $label=New-ModGuiLabel $Text $Size -Bold:$Bold -Muted:$Muted
    $label.AutoSize=$false;$label.UseMnemonic=$false
    Place-ModWidget $Card $label $X $Y $W $H $tl
    return $label
}
function Add-ModPackButton($Card,[string]$Text,[string]$Key,[string]$Label,[switch]$Primary){
    $button=New-ModGuiButton $Text -Primary:$Primary;$button.AutoSize=$false
    $button.Tag=[pscustomobject]@{key=$Key;label=$Label}
    Place-ModWidget $Card $button 480 15 177 38 $tl
    $button.Add_Click({param($sender,$e);Start-ModDashboardAction $sender.Tag.key $sender.Tag.label})
    [void]$script:guiActionButtons.Add($button)
    return $button
}
[void](Add-ModPackText $packCard 'Holiday Pack - Santa & The Grinch' 11 13 5 447 23 -Bold)
[void](Add-ModPackText $packCard "A holiday showdown with custom looks that move, duck and`npunch along with your boxers." 9 13 30 447 34 -Muted)
$script:guiPackInstall=Add-ModPackButton $packCard 'Install Pack' '15' 'Install Holiday Pack' -Primary
foreach($row in @(
    @(78,20,'Santa','Red hat, long white beard and hair, white eyebrows and a bigger belly.'),
    @(104,20,'The Grinch','Green skin, a shaggy tuft and extra fur that matches his hair color.'),
    @(130,36,'Where you see it','In the ring, and on the health bar, cutman, press conference and winner screens.'),
    @(172,20,'What stays the same','Every other boxer, all stats, your roster and your careers.')
)){
    [void](Add-ModPackText $packCard $row[2] 9 13 $row[0] 134 20 -Bold)
    [void](Add-ModPackText $packCard $row[3] 9 150 $row[0] 508 $row[1] -Muted)
}
[void](Add-ModPackText $packCard 'Roster check' 9 13 198 134 20 -Bold)
$script:guiPackStatus=Add-ModPackText $packCard 'Checking your game...' 9 150 198 508 20 -Bold
$script:guiPackHelp=Add-ModPackText $packCard '' 9 150 220 508 36 -Muted
$packRemoveCard=New-Object System.Windows.Forms.Panel
$packRemoveCard.BackColor=$script:ModGuiSurface;$packRemoveCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $customPlus $packRemoveCard 0 359 674 68 $tl
[void](Add-ModPackText $packRemoveCard 'Remove Holiday Pack' 11 13 5 447 23 -Bold)
[void](Add-ModPackText $packRemoveCard "Takes out the holiday looks, Santa and The Grinch. Your roster,`ncareers and other boxers are kept." 9 13 30 447 34 -Muted)
$script:guiPackRemove=Add-ModPackButton $packRemoveCard 'Remove Pack' '16' 'Remove Holiday Pack'

$packSoonCard=New-Object System.Windows.Forms.Panel
$packSoonCard.BackColor=$script:ModGuiSurface;$packSoonCard.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
Place-ModWidget $customPlus $packSoonCard 0 435 674 68 $tl
[void](Add-ModPackText $packSoonCard 'Coming Soon' 11 13 5 447 23 -Bold)
[void](Add-ModPackText $packSoonCard "New challengers are on the way. Custom boxers and public figures are stepping into the ring,`neach with a look made just for them." 9 13 30 645 34 -Muted)

# data.win is large, so it is read in the background and only again after it changes.
$script:guiPackLook=$null;$script:guiPackKey='';$script:guiPackHash='';$script:guiPackJob=$null
$script:guiKnownBuild=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json')))
function Get-ModPackFileKey {
    $live=Join-Path $script:guiRoot 'data.win'
    if(!(Test-Path -LiteralPath $live -PathType Leaf)){return ''}
    $item=Get-Item -LiteralPath $live
    return ($item.FullName+'|'+$item.Length+'|'+$item.LastWriteTimeUtc.Ticks)
}
function Update-ModPackStatus {
    $key=Get-ModPackFileKey
    if($null -ne $script:guiPackJob -and $script:guiPackJob.async.IsCompleted){
        $done=$script:guiPackJob;$script:guiPackJob=$null
        try{$result=@($done.shell.EndInvoke($done.async));if($result.Count -eq 1 -and $result[0]){$script:guiPackHash=[string]$result[0];$script:guiPackKey=$done.key}}
        catch{Write-ModLog ('Roster check: '+$_.Exception.Message) 'WARN'}
        finally{$done.shell.Dispose()}
    }
    $state='Checking'
    if(!$key){$state='NoGame'}
    elseif($key -ceq $script:guiPackKey){$state=Get-ModPackState $script:guiPackHash (Get-ModStaminaPatchState (Join-Path $script:guiRoot 'data.win')) $script:guiKnownBuild}
    elseif($null -eq $script:guiPackJob -and $null -eq $script:guiJob){
        # Shared for writing and deleting, so this never blocks an install or the game.
        $shell=[PowerShell]::Create().AddScript({
            param($Path)
            $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            $sha=[Security.Cryptography.SHA256]::Create()
            try{[BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','')}finally{$sha.Dispose();$stream.Dispose()}
        }).AddArgument((Join-Path $script:guiRoot 'data.win'))
        $script:guiPackJob=[pscustomobject]@{shell=$shell;async=$shell.BeginInvoke();key=$key}
    }
    $view=switch($state){
        'Ready'{@('Enhanced Roster is installed. You are ready to install the pack.','Close Bruisers, then select Install Pack.','Blue')}
        'Installed'{@('The Holiday Pack is installed.','Find Santa Claus and The Grinch in Quick Play > Custom.','Blue')}
        'BrokenPack'{@('This is the first Holiday Pack build, which stops the game.','Close Bruisers and select Remove Pack, then install the pack again.','Red')}
        'NoRoster'{@('Enhanced Roster is not installed. You need it before this pack.','Open the Roster tab, find Enhanced Roster at the top and select Install / Update. Then come back here.','Red')}
        'OldRoster'{@('Your Enhanced Roster is an older version. Update it before this pack.','Open the Roster tab, find Enhanced Roster at the top and select Install / Update. Then come back here.','Red')}
        'Cheat'{@('Free Punches is on. Turn it off before you change the pack.','Open the Cheats tab and disable Free Punches. Then come back here.','Red')}
        'Unsupported'{@('This game version is not supported by the pack yet.','Nothing will be changed. If Steam just updated Bruisers, check for a launcher update.','Red')}
        'NoGame'{@('Choose your Bruisers game folder first.','Select Browse Game Folder on the right.','Red')}
        default{@('Checking your game...','This takes a few seconds.','Muted')}
    }
    if($script:guiPackStatus.Text -cne $view[0]){$script:guiPackStatus.Text=$view[0]}
    if($script:guiPackHelp.Text -cne $view[1]){$script:guiPackHelp.Text=$view[1]}
    $script:guiPackStatus.ForeColor=switch($view[2]){'Blue'{$script:ModGuiBlue} 'Red'{$script:ModGuiRed} default{$script:ModGuiMuted}}
    $free=($null -eq $script:guiJob)
    $ready=($free -and $state -eq 'Ready')
    if($script:guiPackInstall.Enabled -ne $ready -or $null -eq $script:guiPackLook){Set-ModGuiButtonTheme $script:guiPackInstall $ready;$script:guiPackLook=$ready}
    $script:guiPackInstall.Enabled=$ready
    # Also available when a Steam update took the looks out but left the pack's boxers.
    $folder=Join-Path $script:guiRoot 'mods\Taes Enhanced Roster\CustomBoxers'
    $left=(Test-Path -LiteralPath (Join-Path $folder 'Santa_Claus.json')) -or (Test-Path -LiteralPath (Join-Path $folder 'The_Grinch.json'))
    $script:guiPackRemove.Enabled=($free -and ($state -in @('Installed','BrokenPack') -or ($left -and $state -in @('Ready','NoRoster','OldRoster','Unsupported'))))
}
