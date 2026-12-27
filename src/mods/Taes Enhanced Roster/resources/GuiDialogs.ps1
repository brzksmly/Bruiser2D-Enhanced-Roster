# Questions for the visual launcher. This process has no window: it hands each question to the
# launcher, which shows it in its own window, and waits for the answer.
. (Join-Path $PSScriptRoot 'GuiProcess.ps1')
$script:GuiPage='Setup'
$script:GuiNotes=New-Object 'System.Collections.Generic.List[string]'
$script:GuiOptions=New-Object 'System.Collections.Generic.List[object]'
function Add-ModGuiNote([string]$Message){
    if(![string]::IsNullOrWhiteSpace($Message)){
        $script:GuiNotes.Add($Message)
        if($script:GuiNotes.Count -gt 600){$script:GuiNotes.RemoveAt(0)}
    }
}
function Set-ModGuiPage([string]$Title){
    if($Title -eq 'Experimental Hot Reload'){$Title='Hot Reload (Experimental)'}
    $script:GuiPage=$Title;$script:GuiNotes.Clear();$script:GuiOptions.Clear()
}
function Add-ModGuiOption([string]$Key,[string]$Label,[string]$HelpText){
    $script:GuiOptions.Add([pscustomobject]@{key=$Key;label=$Label;help=$HelpText})
}
# Existing scripts use these direct presentation cmdlets in addition to Show-Note.
# Override only in GUI workers; do not emit pipeline objects or use the console.
function Write-Host {
    param([Parameter(Position=0,ValueFromRemainingArguments=$true)][object]$Object,[ConsoleColor]$ForegroundColor=[ConsoleColor]::Gray,[switch]$NoNewline)
    $message=([string[]]@($Object)) -join ' '
    $level='INFO';if($ForegroundColor -eq 'Red'){$level='ERROR'}elseif($ForegroundColor -eq 'Yellow'){$level='WARN'}elseif($ForegroundColor -eq 'Green'){$level='OK'}
    Add-ModGuiNote $message
    if($message){Write-ModLog $message $level}
}
function Write-Warning {
    param([Parameter(Position=0,Mandatory=$true)][string]$Message)
    Add-ModGuiNote ('Warning: '+$Message);Write-ModLog $Message 'WARN'
}
function Get-ModGuiChoiceRows([string[]]$Allowed){
    $seen=@{}
    foreach($opt in $script:GuiOptions){
        if($Allowed -contains $opt.key -and !$seen.ContainsKey($opt.key)){$seen[$opt.key]=$true;$opt}
    }
    foreach($k in $Allowed){
        if($seen.ContainsKey($k) -or ($k -eq 'apply' -and $seen.ContainsKey('1'))){continue}
        $name=switch($k){'Y'{'Yes'} 'N'{'No / keep unchanged'} '0'{'Cancel / return'} '1'{'Continue / ready'} default{$k}}
        [pscustomobject]@{key=$k;label=$name;help=''}
    }
}
function Request-ModGuiAnswer($Ask){
    $dir=[string]$env:TAE_ROSTER_ASK;$owner=0
    if(!$dir -or ![IO.Directory]::Exists($dir) -or ![int]::TryParse([string]$env:TAE_ROSTER_ASK_PID,[ref]$owner)){throw 'The launcher window could not be found. Nothing was changed. Close the launcher and open it again.'}
    $id=[Guid]::NewGuid().ToString('N');$reply=Join-Path $dir ('answer-'+$id+'.txt');$file=Join-Path $dir ('ask-'+$id+'.json')
    $Ask.reply=$reply
    [IO.File]::WriteAllText($file+'.part',(ConvertTo-Json -InputObject ([pscustomobject]$Ask) -Depth 5),[Text.UTF8Encoding]::new($false))
    [IO.File]::Move($file+'.part',$file)
    $wait=0
    while(![IO.File]::Exists($reply)){
        [Threading.Thread]::Sleep(100);$wait++
        # Never go on without an answer if the launcher is gone.
        if($wait%20 -eq 0 -and $null -eq (Get-Process -Id $owner -ErrorAction SilentlyContinue)){throw 'The launcher was closed before the question was answered. The action stopped.'}
    }
    $answer=[IO.File]::ReadAllText($reply).Trim();[IO.File]::Delete($reply)
    $script:GuiOptions.Clear()
    return $answer
}
function Show-ModGuiChoice([string]$Prompt,[string[]]$Allowed,[string]$Default){
    $displayPrompt=$Prompt -replace '\s*\(Y/N, Enter = [YN]\)\s*$','' -replace '\s*\(Enter = [^)]*\)\s*$',''
    if($displayPrompt -match '^Choose (?:\d|an option)'){$displayPrompt='Choose an option below.'}
    elseif($Prompt -match '^Press Enter when (ready|closed)'){$displayPrompt='Select Continue when ready, or Cancel to stop.'}
    $ask=@{kind='List';page=$script:GuiPage;prompt=$displayPrompt;notes=($script:GuiNotes -join [Environment]::NewLine);default=$Default;rows=@();reply=''}
    if($Allowed.Count -eq 2 -and $Allowed -contains 'Y' -and $Allowed -contains 'N'){$ask.kind='YesNo'}
    else{$ask.rows=@(Get-ModGuiChoiceRows $Allowed | ForEach-Object {[pscustomobject]@{key=[string]$_.key;label=[string]$_.label;help=[string]$_.help}})}
    return (Request-ModGuiAnswer $ask)
}
function Show-ModGuiBatch($Candidates,[string]$Action,[int]$MaxCount,[bool]$AllowAll){
    $rows=@(foreach($entry in $Candidates){
        $line=[string]$entry.name;if($Action -eq 'Add' -and $entry.file){$line+='  |  '+[string]$entry.file}
        [pscustomobject]@{key='';label=$line;help=''}
    })
    return (Request-ModGuiAnswer @{kind='Batch';page=$script:GuiPage;prompt="Select fighters to $($Action.ToLowerInvariant()). Maximum: $MaxCount.";notes=($script:GuiNotes -join [Environment]::NewLine);default='0';rows=$rows;action=$Action;max=$MaxCount;all=$AllowAll;reply=''})
}
