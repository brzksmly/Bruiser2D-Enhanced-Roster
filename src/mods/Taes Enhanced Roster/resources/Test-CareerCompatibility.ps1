# Exercise the actual career converter, preview and commit using invented saves.
# Never opens a real game save, starts the game, opens a dialog or uses the network.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'CareerMod.ps1') -FunctionsOnly
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Show-Page {param($Title,$Color)}
function Show-OK {param($Message)}
function Show-Note {param($Message)}
function Show-Option {param($Key,$Label,$HelpText,$KeyColor)}
function Read-Choice {param($Prompt,$Allowed,$Default);return $script:testChoice}
function PickFile {param($Title,$Initial,$Filter);return (Join-Path $PSScriptRoot 'career-roster-default.json')}
function Clone-Test($Value){return (ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Value -Depth 100))}
function New-TestCareer{
    $template=ReadJson (Join-Path $PSScriptRoot 'creator-template.json')
    $player=Clone-Test $template;$player.nameID='Synthetic Player';$player.ranking=60;$player.rankingBK=60
    $opponent=Clone-Test $template;$opponent.nameID='Synthetic Amateur'
    $player.skill=@(4,6,5,7,6,4);$opponent.skill=@(3,4,5,6,7,8)
    $pro=@();$bk=@()
    for($i=0;$i -lt 60;$i++){
        $a=Clone-Test $template;$a.nameID="Synthetic Professional $i";$a.ranking=$i;$a.skill=@(12,14,16,18,20,22)
        $b=Clone-Test $template;$b.nameID="Synthetic Bareknuckle $i";$b.rankingBK=$i;$b.skill=@(10,12,14,16,18,20)
        $pro+=$a;$bk+=$b
    }
    $pro+=(Clone-Test $player);$bk+=(Clone-Test $player)
    return [pscustomobject]@{
        careerWeek=0;activeWeek=0;activeYear=0;activeDay=6;newPlayer=$true
        tutorial=[pscustomobject]@{progress=2;showIntro=$true}
        tournament=[pscustomobject]@{active=$false;bracketPending=$false;awardPending=$false}
        myName=$player.nameID;fighterPlayer=$player;fighterOpponent=$opponent
        proFighter=$pro;bkFighter=$bk;fightLog=@();oppWeightPlanName=$opponent.nameID;oppWeightPlanDay=4
        winsAmateur=0;lossesAmateur=0;drawsAmateur=0;winsBareknuckle=0;lossesBareknuckle=0;drawsBareknuckle=0;wentPro=$false
        professionalStatus=1;hasOpponent=$false;oppCampRollPending=$false;skillPoints=0;cash=12345;xp=27
        storyState=[pscustomobject]@{stage='tutorial';nested=@('note',42,$true,$null)}
    }
}
function Write-TestSave($Value){[IO.File]::WriteAllText($script:SaveFile,(ConvertTo-Json -InputObject $Value -Depth 100))}
function Run-TestAttempt{
    $script:careerApplied=$false;$script:careerCancelled=$false;$script:careerShuffleRequested=$false
    InvokeCareerAttempt
}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('BruiserCareerCompatTest-'+[Guid]::NewGuid().ToString('N'))
$envBackup=$env:LOCALAPPDATA
try{
    [void][IO.Directory]::CreateDirectory($fixture)
    $env:LOCALAPPDATA=$fixture
    $script:ModRoot=Join-Path $fixture 'mod'
    $script:GameRoot=$fixture
    $script:SaveFile=Join-Path $fixture 'slot_0.json'
    $script:ModVersion=([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'mod-version.txt'))).Trim()
    # Both built-in and compatible external full-roster paths exercise the
    # same actual converter and on-disk verification.
    foreach($custom in @($false,$true)){
        $script:UseCustomRoster=$custom
        $script:testChoice='1'
        $original=New-TestCareer
        Write-TestSave $original
        $hash=Hash $script:SaveFile
        Run-TestAttempt
        Assert-Test $script:careerApplied 'Day-six career was not converted.'
        $actual=ReadJson $script:SaveFile
        foreach($key in $original.PSObject.Properties.Name){
            if($key -notin @('proFighter','bkFighter')){AssertJsonValues ($original.$key) ($actual.$key) $key}
        }
        $changed=0
        foreach($key in @('proFighter','bkFighter')){
            Assert-Test ($actual.$key.Length -eq 61) 'Ladder length changed.'
            for($i=0;$i -lt 61;$i++){
                $a=$original.$key[$i];$b=$actual.$key[$i]
                if($a.nameID -cne $b.nameID){$changed++}
                Assert-Test ((SumSkills $a.skill) -eq (SumSkills $b.skill)) 'Skill budget changed.'
                foreach($field in $a.PSObject.Properties.Name){
                    if($allowedFields -notcontains $field){AssertJsonValues ($a.$field) ($b.$field) "$key.$i.$field"}
                }
            }
            AssertJsonValues ($original.$key[60]) ($actual.$key[60]) "$key.player"
        }
        Assert-Test ($changed -eq 89) 'Conversion count is not 89.'
        $backup=Join-Path $script:ModRoot ('backups\career\'+$hash+'.json')
        Assert-Test ((Test-Path -LiteralPath $backup -PathType Leaf) -and (Hash $backup) -ceq $hash) 'Verified original backup missing.'
    }
    $script:UseCustomRoster=$false
    $script:testChoice='0'
    Write-TestSave (New-TestCareer)
    $hash=Hash $script:SaveFile
    Run-TestAttempt
    Assert-Test ($script:careerCancelled -and (Hash $script:SaveFile) -ceq $hash) 'Cancelling preview wrote the career.'

    # Guard regression: any advanced week, fought record, active bout, pending
    # tournament, or malformed counter must stop without a save write.
    $script:testChoice='1'
    foreach($bad in @('week','day','fractionalDay','stringDay','history','playerRecord','careerRecord','activeBout','tournament','pending','pendingCamp','pro','malformedCounter','nameReference','embeddedReference')){
        $s=New-TestCareer
        switch($bad){
            'week'{$s.careerWeek=1}
            'day'{$s.activeDay=7}
            'fractionalDay'{$s.activeDay=6.5}
            'stringDay'{$s.activeDay='6'}
            'history'{$s.fightLog=@([pscustomobject]@{name='Synthetic Amateur'})}
            'playerRecord'{$s.fighterPlayer.fightsCount=1}
            'careerRecord'{$s.winsAmateur=1}
            'activeBout'{$s.hasOpponent=$true}
            'tournament'{$s.tournament.active=$true}
            'pending'{$s.tournament.bracketPending=$true}
            'pendingCamp'{$s.oppCampRollPending=$true}
            'pro'{$s.wentPro=$true}
            'malformedCounter'{$s.winsAmateur='0'}
            'nameReference'{$s.storyState.stage='Synthetic Professional 0'}
            'embeddedReference'{$s.storyState.stage='Next news: Synthetic Professional 0 is in the gym.'}
        }
        Write-TestSave $s
        $hash=Hash $script:SaveFile
        $threw=$false;try{Run-TestAttempt}catch{$threw=$true}
        Assert-Test ($threw -and (Hash $script:SaveFile) -ceq $hash) "Unsafe career was not safely rejected: $bad"
    }
    # Preserve the original day-zero pathway.
    $s=New-TestCareer;$s.activeDay=0;$s.newPlayer=$false
    Write-TestSave $s
    Run-TestAttempt
    Assert-Test $script:careerApplied 'Original day-zero conversion regressed.'
    Write-Host 'PASS: actual career converter (built-in + custom full export), day six, player/opponent/records, backup, cancel, 15 unsafe cases and day zero.' -ForegroundColor Green
}finally{
    $env:LOCALAPPDATA=$envBackup
    if(Test-Path -LiteralPath $fixture){Remove-Item -LiteralPath $fixture -Recurse -Force}
}
