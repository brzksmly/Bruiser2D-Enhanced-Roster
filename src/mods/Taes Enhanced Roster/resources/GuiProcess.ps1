# Launch an existing Windows PowerShell script without displaying a console.
# Separate arguments are quoted using the Windows command-line escaping rules.
function ConvertTo-ModWindowsArg([string]$Value){
    if($null -eq $Value){$Value=''}
    $quoted=[regex]::Replace($Value,'(\\*)"','$1$1\"')
    $quoted=[regex]::Replace($quoted,'(\\+)$','$1$1')
    return ('"'+$quoted+'"')
}
function Get-ModProcessArguments([string]$Target,[string[]]$Arguments=@(),[switch]$GuiWorker){
    $parts=@('-NoLogo','-NoProfile','-STA','-ExecutionPolicy','Bypass')
    if($GuiWorker){$parts+= '-NonInteractive'}
    $parts+=@('-File',$Target)+@($Arguments)
    return (($parts | ForEach-Object {ConvertTo-ModWindowsArg ([string]$_)}) -join ' ')
}
function Start-ModHiddenScript([string]$Target,[string[]]$Arguments=@(),[switch]$Visible){
    if(!(Test-Path -LiteralPath $Target -PathType Leaf)){throw "Missing script: $Target. Re-extract the full update."}
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($Target,[ref]$tokens,[ref]$parseErrors)
    if(@($parseErrors).Count -gt 0){throw ('Cannot start '+[IO.Path]::GetFileName($Target)+': '+($parseErrors -join '; '))}
    $stamp='TaeRosterGui-'+[Guid]::NewGuid().ToString('N')
    $out=Join-Path ([IO.Path]::GetTempPath()) ($stamp+'.out')
    $err=Join-Path ([IO.Path]::GetTempPath()) ($stamp+'.err')
    try{
        $windowStyle='Hidden';if($Visible){$windowStyle='Normal'}
        $p=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList (Get-ModProcessArguments $Target $Arguments -GuiWorker) -WindowStyle $windowStyle -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -ErrorAction Stop
        return [pscustomobject]@{process=$p;stdout=$out;stderr=$err}
    }catch{
        foreach($f in @($out,$err)){if(Test-Path -LiteralPath $f){Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue}}
        throw
    }
}
function Complete-ModHiddenScript($Job){
    # The caller waits for exit; never kill or interrupt a roster operation.
    if(!$Job.process.HasExited){$Job.process.WaitForExit()}
    $code=$Job.process.ExitCode
    foreach($f in @($Job.stdout,$Job.stderr)){
        try{
            if(Test-Path -LiteralPath $f){
                $text=[IO.File]::ReadAllText($f).Trim()
                if($text){$level='INFO';if($f -eq $Job.stderr){$level='WARN'};Write-ModLog ('Child output: '+$text) $level}
            }
        }catch{}finally{Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue}
    }
    $Job.process.Dispose()
    return [int]$code
}
function Invoke-ModHiddenScript([string]$Target,[string[]]$Arguments=@()){
    $job=Start-ModHiddenScript $Target $Arguments
    return (Complete-ModHiddenScript $job)
}
