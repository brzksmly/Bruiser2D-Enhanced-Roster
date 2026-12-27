# Synthetic career save tests; never touches the actual game or save folder.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
. (Join-Path $PSScriptRoot 'HolidayCore.ps1')
. (Join-Path $PSScriptRoot 'CareerTools.ps1')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Assert-ModCheatClosed([string]$Root){if($script:running){throw 'running'}}
function Test-ModPackInGame([string]$GameRoot){return $script:pack}
function Write-ModLog([string]$Message,[string]$Level){}
function Expect-Stop([scriptblock]$Do,[string]$Message){$before=[IO.File]::ReadAllText($file);$stopped=$false;try{[void](& $Do)}catch{$stopped=$true};Assert-Test ($stopped -and [IO.File]::ReadAllText($file) -ceq $before) $Message}
$root=Join-Path ([IO.Path]::GetTempPath()) ('TaeCareerTest-'+[Guid]::NewGuid().ToString('N'));$oldEnv=$env:LOCALAPPDATA
try{
    $env:LOCALAPPDATA=$root;$saves=Join-Path $root 'new_boxing_game_0_1\savedata';[void][IO.Directory]::CreateDirectory($saves)
    $file=Join-Path $saves 'slot_0.json';$meta=Join-Path $saves 'slot_md_0.json';$slot='slot_0.json';$script:running=$false;$script:pack=$false
    $look='"skinCol":3.0,"hairStyle":7.0,"hairCol":4.0,"faceStyle":3.0,"height":0.0,"fat":0.0,"flagStyle":0.0,"patternStyle":1.0,"patternCol":16.0,"shortsCol":16.0,"waistbandCol":13.0,"glovesCol":0.0,"wrapsCol":16.0,"bootsCol":16.0,"lacesCol":0.0'
    $one='{"nameID":"Rival \"Ace\" O''Neil, {x}","skinCol":2.0,"scarTissue":9.0,"wins":44.0}'
    $me='{"nameID":"TAE","skinCol":4.0,"scarTissue":0.0,"wins":0.0}'
    $raw="{`r`n  ""note"":""fighterPlayer: { cash 5 } [\""x\""]"",""careerID"":""46381.04_1"",""myName"":""TAE"",""fighterPlayer"":{""scarTissue"":4.0,""contraband"":[false,true],""vitals"":[[90.0,100.0],[80.0,95.0]],$look,""age"":21.0,""wins"":3.0,""losses"":1.0,""draws"":0.0,""nameID"":""TAE"",""skill"":[5.0,5.0]},""fighterOpponent"":$one,""proFighter"":[$one,$me],""bkFighter"":[$me,$one],""professionalStatus"":2.0,""winsAmateur"":2.0,""lossesAmateur"":0.0,""drawsAmateur"":0.0,""winsBareknuckle"":0.0,""lossesBareknuckle"":0.0,""drawsBareknuckle"":0.0,""heartDamage"":12.5,""skillPoints"":2.0,""cash"":42.0}"
    [IO.File]::WriteAllText($file,$raw);[IO.File]::WriteAllText($meta,'{"save_name":"TAE","version_id":1.0}')
    $info=Get-ModCareerInfo $raw
    Assert-Test ($info.name -ceq 'TAE' -and $info.level -ceq 'Pro' -and $info.age -eq 21 -and $info.record -ceq '3-1-0' -and $info.fights -eq 6 -and $info.opponent -ceq 'Rival "Ace" O''Neil, {x}') 'Career details were read incorrectly.'
    Assert-Test ((Get-ModCareerInfo $raw.Replace('professionalStatus":2.0','professionalStatus":1.0')).record -ceq '2-0-0' -and (Get-ModCareerInfo $raw.Replace('professionalStatus":2.0','professionalStatus":0.0')).level -ceq 'Bare-Knuckle') 'Career levels were read incorrectly.'
    # Money and skill points: only that number changes, one step of undo, and undo stops after the value moves
    Assert-Test (!(Test-ModUndoValue $root $slot 'cash' $info)) 'Undo was offered with nothing to undo.'
    [void](Set-ModCareerValue $root $slot 'cash' 'Add' 10000);[void](Set-ModCareerValue $root $slot 'cash' 'Add' 1000000)
    Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw.Replace('cash":42.0','cash":1010042')) 'Adding money changed something else.'
    [void](Set-ModCareerValue $root $slot 'cash' 'Undo');Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw.Replace('cash":42.0','cash":10042')) 'Undo did not go back one step.'
    Expect-Stop {Set-ModCareerValue $root $slot 'cash' 'Undo'} 'Undo worked twice.'
    [void](Set-ModCareerValue $root $slot 'cash' 'Lose');Assert-Test ((Get-ModCareerInfo ([IO.File]::ReadAllText($file))).cash -eq 0) 'Lose All Money failed.'
    [void](Set-ModCareerValue $root $slot 'cash' 'Undo');[IO.File]::WriteAllText($file,$raw)
    foreach($n in @(5,10,25,50)){[void](Set-ModCareerValue $root $slot 'skillPoints' 'Add' $n)}
    Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw.Replace('skillPoints":2.0','skillPoints":92')) 'Adding skill points changed something else.'
    [IO.File]::WriteAllText($file,$raw.Replace('skillPoints":2.0','skillPoints":91.0'));Expect-Stop {Set-ModCareerValue $root $slot 'skillPoints' 'Undo'} 'Undo overwrote progress.'
    Expect-Stop {Set-ModCareerValue $root $slot 'cash' 'Add' 77} 'An unlisted amount was accepted.'
    Expect-Stop {Set-ModCareerValue $root 'slot_9.json' 'cash' 'Lose'} 'A missing slot was accepted.'
    $script:running=$true;Expect-Stop {Set-ModCareerValue $root $slot 'cash' 'Lose'} 'Changed a save while the game was running.';$script:running=$false
    # A v0.6 receipt can still be undone
    [IO.File]::WriteAllText($file,$raw.Replace('cash":42.0','cash":100000000.0'))
    [IO.File]::WriteAllText((Get-ModCareerFile $root $slot 'cash.receipt'),'{"careerID":"46381.04_1","field":"cash","original":"42.0","applied":"100000000"}')
    [void](Set-ModCareerValue $root $slot 'cash' 'Undo');Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw) 'An older receipt could not be undone.'
    # Heal: only the player
    [void](Invoke-ModCareerHeal $root $slot)
    Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw.Replace('heartDamage":12.5','heartDamage":0.0').Replace('scarTissue":4.0','scarTissue":0.0')) 'Healing changed something else.'
    # Backup and restore
    [IO.File]::WriteAllText($file,$raw);Assert-Test ($null -eq (Get-ModCareerBackupInfo $root $slot)) 'A backup was reported before one was made.'
    [void](Save-ModCareerBackup $root $slot);[void](Set-ModCareerValue $root $slot 'cash' 'Lose');[IO.File]::WriteAllText($meta,'{}')
    [void](Restore-ModCareerBackup $root $slot);Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw -and [IO.File]::ReadAllText($meta) -match 'TAE') 'The backup was not restored exactly.'
    [IO.File]::AppendAllText((Get-ModCareerFile $root $slot 'career'),' ');Expect-Stop {Restore-ModCareerBackup $root $slot} 'A damaged backup was restored.'
    # Rematch: the last save before the fight comes back; training saves are not fights
    $script:ModFightWatch=@{};$n=0
    function Put-Save([string]$Text){$script:n++;[IO.File]::WriteAllText($file,$Text);[IO.File]::SetLastWriteTimeUtc($file,([DateTime]::UtcNow.AddMinutes($script:n)))}
    $script:n=0;Put-Save $raw;Update-ModFightWatch $root
    $ready=$raw.Replace('cash":42.0','cash":77.0');Put-Save $ready;Update-ModFightWatch $root
    Assert-Test ($null -eq (Get-ModRematch $root $slot (Get-ModCareerInfo $ready))) 'A rematch was offered before a fight.'
    $lost=$ready.Replace('losses":1.0','losses":2.0');Put-Save $lost;Update-ModFightWatch $root
    $later=$lost.Replace('cash":77.0','cash":500.0');Put-Save $later;Update-ModFightWatch $root
    $fight=Get-ModRematch $root $slot (Get-ModCareerInfo $later);Assert-Test ($null -ne $fight -and $fight.opponent -ceq 'Rival "Ace" O''Neil, {x}') 'No rematch after a fight.'
    [void](Invoke-ModRematch $root $slot);Assert-Test ([IO.File]::ReadAllText($file) -ceq $ready) 'The rematch did not go back to the save before the fight.'
    Assert-Test ($null -eq (Get-ModRematch $root $slot (Get-ModCareerInfo $ready))) 'A rematch was offered twice.'
    $other=$lost.Replace('46381.04_1','9_9');Put-Save $other;Update-ModFightWatch $root;Assert-Test ($null -eq (Get-ModRematch $root $slot (Get-ModCareerInfo $other))) 'A rematch crossed into another career.'
    # Launcher opened after the fight: the game's own previous save is used
    Remove-Item -LiteralPath (Get-ModCareerFile $root $slot 'rematch-info') -Force;$script:ModFightWatch=@{}
    [IO.File]::WriteAllText((Join-Path $saves 'slot_0.backup'),$ready);Put-Save $lost;Update-ModFightWatch $root
    Assert-Test ($null -ne (Get-ModRematch $root $slot (Get-ModCareerInfo $lost))) 'The previous save was not used.'
    [IO.File]::WriteAllText($file,'{"half');[IO.File]::SetLastWriteTimeUtc($file,[DateTime]::UtcNow.AddHours(3));Update-ModFightWatch $root
    # Import Look: only the look, exact undo
    [IO.File]::WriteAllText($file,$raw);[IO.File]::WriteAllText($meta,'{"save_name":"TAE","version_id":1.0}')
    $kimbo=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Examples\Kimbo_Slice_Created.json')))
    $grinch=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Examples\The_Grinch.json')))
    [void](Import-ModCareerLook $root $slot $kimbo);$text=[IO.File]::ReadAllText($file);$now=Get-ModCareerLook $text
    foreach($key in $now.Keys){Assert-Test ((ConvertTo-ModNumber $now[$key]) -eq [double]$kimbo.$key) "Look value was not imported: $key"}
    $save=ConvertFrom-Json -InputObject $text;Assert-Test ($save.fighterPlayer.nameID -ceq 'TAE' -and $save.fighterPlayer.wins -eq 3 -and $save.fighterPlayer.scarTissue -eq 4 -and $save.proFighter[0].skinCol -eq 2 -and $save.proFighter[1].skinCol -eq 4 -and $save.cash -eq 42) 'Importing a look changed something else.'
    [void](Undo-ModCareerLook $root $slot);Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw) 'The old look was not restored exactly.'
    # Special looks: need the pack, rename every place, green, and go back
    Expect-Stop {Import-ModCareerLook $root $slot $grinch} 'A holiday look was imported without the pack.'
    $script:pack=$true;[void](Import-ModCareerLook $root $slot $grinch);$text=[IO.File]::ReadAllText($file);$save=ConvertFrom-Json -InputObject $text
    Assert-Test ($save.myName -ceq 'The Grinch' -and $save.fighterPlayer.nameID -ceq 'The Grinch' -and $save.fighterPlayer.skinCol -eq 6 -and $save.proFighter[1].nameID -ceq 'The Grinch' -and $save.bkFighter[0].nameID -ceq 'The Grinch' -and $text -notmatch '"TAE"' -and [IO.File]::ReadAllText($meta) -match 'The Grinch') 'The career was not renamed everywhere.'
    [void](Import-ModCareerLook $root $slot $kimbo);Assert-Test ((Get-ModCareerInfo ([IO.File]::ReadAllText($file))).name -ceq 'TAE') 'A regular look did not bring the own name back.'
    [void](Undo-ModCareerLook $root $slot);Assert-Test ((Get-ModCareerInfo ([IO.File]::ReadAllText($file))).name -ceq 'The Grinch') 'Undo did not go back one look.'
    $entry=@(Get-ModSpecialCareers $root);Assert-Test ($entry.Count -eq 1 -and $entry[0].own -ceq 'TAE') 'A holiday career was not found.'
    [void](Reset-ModSpecialCareer $root $entry[0]);Assert-Test ((Get-ModCareerInfo ([IO.File]::ReadAllText($file))).name -ceq 'TAE' -and @(Get-ModSpecialCareers $root).Count -eq 0) 'The own name was not restored.'
    [IO.File]::WriteAllText($file,$raw);[void](Import-ModCareerLook $root $slot $grinch);$script:pack=$false
    [IO.File]::WriteAllText($file,([IO.File]::ReadAllText($file)).Replace('"skinCol":6.0','"skinCol":1.0'))
    [void](Reset-ModSpecialCareer $root (@(Get-ModSpecialCareers $root)[0]));Assert-Test ([IO.File]::ReadAllText($file) -ceq $raw) 'The old name and look were not restored after the pack was gone.'
    $script:pack=$true;[IO.File]::WriteAllText($file,$raw.Replace('{"nameID":"TAE","skinCol":4.0','{"nameID":"The Grinch","skinCol":4.0'));Expect-Stop {Import-ModCareerLook $root $slot $grinch} 'Two boxers with the same name were created.'
    Write-Host 'PASS: career details, money, skill points, heal, backup, rematch, imported looks, names and every undo.' -ForegroundColor Green
}finally{
    $env:LOCALAPPDATA=$oldEnv
    if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
}
