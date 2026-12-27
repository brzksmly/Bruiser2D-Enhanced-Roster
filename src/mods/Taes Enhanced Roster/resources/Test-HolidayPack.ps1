# Synthetic Holiday Pack and game backup tests. Never touches the actual game or saves.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'GameBackup.ps1')
. (Join-Path $PSScriptRoot 'HolidayCore.ps1')
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
Add-Type -Path (Join-Path $PSScriptRoot 'HolidayPatch.cs')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Write-ModLog([string]$Message,[string]$Level){}
function Get-BruisersProcesses([string]$GameRoot){}
function New-TestPack([byte[]]$Source,[byte[]]$Added,[int]$At,[string]$SourceHash,[string]$TargetHash,[string]$Path){
    $memory=New-Object IO.MemoryStream
    $zip=New-Object IO.Compression.GZipStream($memory,[IO.Compression.CompressionMode]::Compress)
    $w=New-Object IO.BinaryWriter($zip)
    $w.Write('TAEPATCH1');$w.Write($SourceHash);$w.Write($TargetHash);$w.Write([int]($Source.Length+$Added.Length))
    $w.Write([byte]1);$w.Write([int]0);$w.Write([int]$At)
    $w.Write([byte]0);$w.Write([int]$Added.Length);$w.Write($Added)
    $w.Write([byte]1);$w.Write([int]$At);$w.Write([int]($Source.Length-$At))
    $w.Write([byte]2);$w.Dispose()
    [IO.File]::WriteAllText($Path,[Convert]::ToBase64String($memory.ToArray()))
}
$root=Join-Path ([IO.Path]::GetTempPath()) ('TaeHolidayTest-'+[Guid]::NewGuid().ToString('N'))
$oldEnv=$env:LOCALAPPDATA
try{
    $mod=Join-Path $root 'mods\Taes Enhanced Roster';$backups=Join-Path $mod 'backups'
    $saves=Join-Path $root 'appdata\new_boxing_game_0_1\savedata'
    foreach($dir in @($backups,$saves)){[void](New-Item -ItemType Directory -Path $dir -Force)}
    $env:LOCALAPPDATA=Join-Path $root 'appdata'
    $live=Join-Path $root 'data.win';$main=Join-Path $root 'data.win.original-backup'

    # Bundled pack matches this build
    $known=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'known-build.json')))
    $reader=New-Object IO.BinaryReader((New-Object IO.Compression.GZipStream((New-Object IO.MemoryStream(,[Convert]::FromBase64String([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'HolidayPack.txt'))))),[IO.Compression.CompressionMode]::Decompress)))
    Assert-Test ($reader.ReadString() -ceq 'TAEPATCH1' -and $reader.ReadString() -ceq $known.patchedSHA256 -and $reader.ReadString() -ceq $known.holidayPatchedSHA256 -and $reader.ReadInt32() -eq $known.holidaySize -and $known.holidaySize -eq $script:ModPackSize) 'Bundled pack does not match known-build.json.'
    $reader.Dispose()

    # Messages shown before an install
    foreach($case in @(@($known.patchedSHA256,'Ready'),@($known.holidayPatchedSHA256,'Installed'),@($known.holidayPreviousSHA256[0],'OldPack'),@($known.holidayPreviousSHA256[1],'OldPack'),@($known.holidayPreviousSHA256[2],'OldPack'),@($known.holidayBrokenSHA256,'BrokenPack'),@($known.originalSHA256,'NoRoster'),@($known.legacyPatchedSHA256,'OldRoster'),@(('0'*64),'Unsupported'))){
        Assert-Test ((Get-ModPackState $case[0] $known) -ceq $case[1]) ('Wrong roster check result: '+$case[1])
    }

    # Backup: made once, checked, moved out of the mod folder, never replaced by a modded file
    [IO.File]::WriteAllText($live,'original game');$hash=Get-ModGameFileHash $live
    Assert-Test ((Save-ModOriginalBackup $root $hash $live) -eq $main -and (Get-ModGameFileHash $main) -ceq $hash) 'First backup failed.'
    [IO.File]::WriteAllText($live,'modded game')
    Assert-Test ((Save-ModOriginalBackup $root $hash $live) -eq $main -and [IO.File]::ReadAllText($main) -ceq 'original game') 'Backup was overwritten by a modded file.'
    foreach($old in @(Get-ModOldBackupPaths $root $hash)){
        [IO.File]::Move($main,$old)
        Assert-Test ((Save-ModOriginalBackup $root $hash) -eq $main -and !(Test-Path -LiteralPath $old)) 'Older backup was not moved.'
        [IO.File]::Copy($main,$old)
        [void](Save-ModOriginalBackup $root $hash)
        Assert-Test (!(Test-Path -LiteralPath $old)) 'Second copy was left behind.'
    }
    [IO.File]::WriteAllText($main,'damaged')
    Assert-Test ($null -eq (Save-ModOriginalBackup $root $hash $live)) 'A damaged backup or modded file was accepted.'
    Assert-Test ([IO.File]::ReadAllText($main) -ceq 'damaged') 'An unknown file was changed.'
    [IO.File]::WriteAllText($live,'updated game');$next=Get-ModGameFileHash $live
    [void](Save-ModOriginalBackup $root $next $live)
    Assert-Test ([IO.File]::ReadAllText($main) -ceq 'updated game' -and [IO.File]::ReadAllText($main+'.old') -ceq 'damaged') 'A new game version was not handled.'

    # Pack file: build, wrong game version, damage
    $bytes=New-Object byte[] 200000;(New-Object Random 7).NextBytes($bytes)
    [IO.File]::WriteAllBytes($live,$bytes)
    $added=New-Object byte[] 668;$want=Join-Path $root 'want.tmp';$out=Join-Path $root 'out.tmp';$pack=Join-Path $root 'pack.txt'
    [IO.File]::WriteAllBytes($want,[byte[]]($bytes[0..99999]+$added+$bytes[100000..199999]))
    $a=Get-ModGameFileHash $live;$b=Get-ModGameFileHash $want
    New-TestPack $bytes $added 100000 $a $b $pack
    [TaeHolidayPatch]::Apply($live,$pack,$out,$a,$b)
    Assert-Test ((Get-ModGameFileHash $out) -ceq $b -and (Get-ModGameFileHash $live) -ceq $a) 'Pack build failed.'
    Remove-Item -LiteralPath $out -Force
    foreach($bad in @('source','target','damage')){
        $stopped=$false
        try{
            if($bad -eq 'source'){[TaeHolidayPatch]::Apply($want,$pack,$out,$a,$b)}
            elseif($bad -eq 'target'){[TaeHolidayPatch]::Apply($live,$pack,$out,$a,$a)}
            else{New-TestPack $bytes (New-Object byte[] 10) 100000 $a $b $pack;[TaeHolidayPatch]::Apply($live,$pack,$out,$a,$b)}
        }catch{$stopped=$true}
        if(Test-Path -LiteralPath $out){Remove-Item -LiteralPath $out -Force}
        Assert-Test $stopped "Problem not refused: $bad"
    }

    # Skin: only the Grinch turns green; every save is cleared afterward
    $raw='{"customFighters":[{"skill":[1.0,2.0],"nameID":"The Grinch","skinCol":1.0},{"nameID":"Santa Claus","skinCol":0.0},{"skinCol":5.0,"nameID":"Green GRINCH"}],"difficulty":6.0}'
    $settings=Join-Path $saves 'settings.json';$slot=Join-Path $saves 'slot_0.json'
    [IO.File]::WriteAllText($settings,$raw);[IO.File]::WriteAllText($slot,'{"rival":{"nameID":"The Grinch","skinCol":6}}')
    Set-ModPackSkin $root $true
    $green='{"customFighters":[{"skill":[1.0,2.0],"nameID":"The Grinch","skinCol":6.0},{"nameID":"Santa Claus","skinCol":0.0},{"skinCol":6.0,"nameID":"Green GRINCH"}],"difficulty":6.0}'
    Assert-Test ([IO.File]::ReadAllText($settings) -ceq $green) 'Green skin was set incorrectly.'
    Sync-ModPackSkin $root
    Assert-Test ([IO.File]::ReadAllText($settings) -ceq $green.Replace('"skinCol":6.0','"skinCol":1.0') -and [IO.File]::ReadAllText($slot) -ceq '{"rival":{"nameID":"The Grinch","skinCol":1}}') 'Green skin was not cleared without the pack.'

    # Ladder rank: boxers saved before v0.6.10 are corrected, with or without the pack; careers are not touched
    $raw='{"customFighters":[{"nameID":"A","ranking":199.0,"rankingBK":199.0},{"nameID":"B","ranking":60.0,"rankingBK":0.0},{"nameID":"C","rankingBK":61,"ranking":59}],"text":"{\"ranking\":199.0}","difficulty":199.0}'
    $fixed='{"customFighters":[{"nameID":"A","ranking":60.0,"rankingBK":60.0},{"nameID":"B","ranking":60.0,"rankingBK":0.0},{"nameID":"C","rankingBK":60,"ranking":59}],"text":"{\"ranking\":60.0}","difficulty":199.0}'
    foreach($greenPass in @($true,$false)){
        [IO.File]::WriteAllText($settings,$raw);[IO.File]::WriteAllText($slot,'{"x":{"ranking":199}}')
        Set-ModPackSkin $root $greenPass
        Assert-Test ([IO.File]::ReadAllText($settings) -ceq $fixed) 'Saved ladder ranks were not corrected.'
        Assert-Test ([IO.File]::ReadAllText($slot) -ceq '{"x":{"ranking":199}}') 'A career save was changed.'
    }

    # Bundled boxers load in the normal game; green comes only with the pack
    $template=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'creator-template.json')))
    $rows=@();foreach($name in @('Santa_Claus.json','The_Grinch.json')){
        $row=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path (Join-Path $PSScriptRoot 'Examples') $name)))
        Assert-BoxerPreset $row $template;Assert-Test ($row.ranking -eq 60 -and $row.rankingBK -eq 60) 'Bundled boxer has a rank outside the ladder.';$rows+=[pscustomobject]@{row=$row;file=$name}
    }
    Set-ModPackProfileLook $root $rows
    Assert-Test ($rows[1].row.skinCol -eq 1) 'Green was used without the pack.'
    $fs=[IO.File]::Create($live);try{$fs.SetLength($script:ModPackSize);foreach($group in $script:ModGameEdits.Keys){foreach($edit in $script:ModGameEdits[$group]){$x=Convert-ModCheatHex $edit.original;$fs.Position=$edit.pack;$fs.Write($x,0,$x.Length)}}}finally{$fs.Dispose()}
    Set-ModPackProfileLook $root $rows
    Assert-Test ($rows[0].row.skinCol -eq 0 -and $rows[1].row.skinCol -eq 6) 'Pack look was not applied to the right boxer.'
    foreach($group in $script:ModGameEdits.Keys){Assert-Test ((Get-ModGameEditState $live $group) -eq 'Off') "$group cannot read the pack version."}
    Write-Host 'PASS: roster check, one clean backup, pack build and refusals, green skin set and cleared, bundled boxers and cheat offsets.' -ForegroundColor Green
}finally{
    $env:LOCALAPPDATA=$oldEnv
    if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
}
