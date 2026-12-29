# The version on the game's main menu follows the launcher. Synthetic files, no game needed.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'GameControl.ps1')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
$script:running=@();$script:warnings=@()
function Get-BruisersProcesses([string]$GameRoot){return $script:running}
function Write-ModLog([string]$Message,[string]$Level='INFO'){if($Level -ne 'INFO'){$script:warnings+=$Message}}
$root=Join-Path ([IO.Path]::GetTempPath()) ('tae-menu-'+[Guid]::NewGuid().ToString('N'))
try{
    $mod=Join-Path $root 'mods\Taes Enhanced Roster'
    foreach($folder in @((Join-Path $root 'loc'),(Join-Path $mod 'resources'),(Join-Path $mod 'backups'))){[void](New-Item -ItemType Directory -Path $folder -Force)}
    $loc=Join-Path $root 'loc\loc_terms.tsv';$state=Join-Path $mod 'backups\install-state.json'
    $versionFile=Join-Path $mod 'resources\mod-version.txt'
    [IO.File]::WriteAllText($versionFile,"0.10.12`r`n")
    $accent=[string][char]0xE9+[char]0x65E5
    # {0} is the mod's text. The second row mentions it too, but is not the version row.
    $rows="Keys`tEnglish`tFrench`r`nUI_Menu_Version`tver. 0.8{0}`tver. 0.8 $accent{0}`r`nUI_Other`tMod | Taes Enhanced Roster Enabled v0.6.9`t$accent`n"
    function Set-Loc([string]$Mark,[bool]$Bom,[bool]$Known){
        [IO.File]::WriteAllText($loc,($rows -f $Mark),[Text.UTF8Encoding]::new($Bom))
        $hash='0'*64;if($Known){$hash=Get-ModMenuFileHash $loc}
        [IO.File]::WriteAllText($state,(ConvertTo-Json ([pscustomobject]@{version='0.6.9';originalSHA256='A'*64;patchedSHA256='B'*64;localeRelativePath='loc\loc_terms.tsv';localeOriginalSHA256='C'*64;localePatchedSHA256=$hash})))
    }
    function Get-State{return (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($state)))}
    foreach($case in @(@(' | Taes Enhanced Roster Enabled v0.6.9',$false),@(' | Taes Enhanced Roster Enabled v0.6.9',$true),@(" | Tae's Roster Mod Enabled v0.6",$false),@(" | Tae's Enhanced Bruiser2D Enabled v0.8.0",$false))){
        Set-Loc $case[0] $case[1] $true
        Sync-ModMenuVersion $root
        $want=$rows -f " | Tae's Enhanced Bruiser2D Enabled v0.10.12"
        $codec=[Text.UTF8Encoding]::new($case[1]);$expected=[Convert]::ToBase64String([byte[]](@($codec.GetPreamble())+@($codec.GetBytes($want))))
        Assert-Test ([Convert]::ToBase64String([IO.File]::ReadAllBytes($loc)) -ceq $expected) 'Something other than the menu version changed, or it did not change.'
        $now=Get-State
        Assert-Test ($now.localePatchedSHA256 -ceq (Get-ModMenuFileHash $loc) -and $now.localeOriginalSHA256 -ceq ('C'*64) -and $now.version -ceq '0.6.9') 'The install record does not match the menu file.'
        $time=[DateTime]::new(2020,1,1);[IO.File]::SetLastWriteTimeUtc($loc,$time);Sync-ModMenuVersion $root
        Assert-Test ([IO.File]::GetLastWriteTimeUtc($loc) -eq $time) 'A current file was written again.'
    }
    # No roster line, or a file from elsewhere: the record is left alone.
    Set-Loc '' $false $false;$plain=Get-ModMenuFileHash $loc;Sync-ModMenuVersion $root
    Assert-Test ((Get-ModMenuFileHash $loc) -ceq $plain) 'A game without the roster was changed.'
    Set-Loc ' | Taes Enhanced Roster Enabled v0.6.9' $false $false;Sync-ModMenuVersion $root
    Assert-Test ([IO.File]::ReadAllText($loc).Contains('ver. 0.8 | Tae''s Enhanced Bruiser2D Enabled v0.10.12') -and (Get-State).localePatchedSHA256 -ceq ('0'*64)) 'An unknown file was handled wrongly.'
    # A running game, or a bad version file, changes nothing.
    Set-Loc ' | Taes Enhanced Roster Enabled v0.6.9' $false $true;$same=Get-ModMenuFileHash $loc
    $script:running=@(1);Sync-ModMenuVersion $root;$script:running=@()
    [IO.File]::WriteAllText($versionFile,'next');Sync-ModMenuVersion $root
    Assert-Test ((Get-ModMenuFileHash $loc) -ceq $same) 'The menu file changed when it should not.'
    Assert-Test ($script:warnings.Count -eq 0) ('Unexpected warning: '+($script:warnings -join '; '))
    Assert-Test (@(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object {$_.Name -like '*tae-version*'}).Count -eq 0) 'Temporary files were left behind.'
    # Both places that must call it.
    foreach($name in @('GuiLauncher.ps1','Launcher.ps1')){Assert-Test ([IO.File]::ReadAllText((Join-Path $PSScriptRoot $name)).Contains('Sync-ModMenuVersion $')) "$name does not refresh the menu version."}
    Assert-Test ([string](Get-Command Start-Bruisers).Definition -match 'Sync-ModMenuVersion \$GameRoot') 'Starting the game does not refresh the menu version.'
}finally{if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}}
Write-Host 'PASS: the game menu shows the launcher version, only that text changes, and Restore still recognises the file.' -ForegroundColor Green
