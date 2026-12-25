# Local troubleshooting logs. Never include raw settings or save contents.
$script:ModLogPath=$null
function Protect-ModLogText([string]$Message){
    if($null -eq $Message){return ''}
    $safe=$Message
    foreach($item in @(
        [pscustomobject]@{path=$env:LOCALAPPDATA;label='%LOCALAPPDATA%'},
        [pscustomobject]@{path=$env:USERPROFILE;label='%USERPROFILE%'},
        [pscustomobject]@{path=$env:TEMP;label='%TEMP%'}
    )){
        if(![string]::IsNullOrWhiteSpace($item.path)){
            $safe=[regex]::Replace($safe,[regex]::Escape($item.path),$item.label,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        }
    }
    $safe=$safe -replace '[\r\n]+',' | '
    if($safe.Length -gt 1500){$safe=$safe.Substring(0,1500)+'...'}
    return $safe
}
function Write-ModLog([string]$Message,[string]$Level='INFO'){
    if(!$script:ModLogPath){return}
    try{
        $stamp=(Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff')
        $safe=Protect-ModLogText $Message
        [IO.File]::AppendAllText($script:ModLogPath,("$stamp [$Level] [PID $PID] $safe"+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    }catch{
        # Diagnostic failure must not interrupt a safe roster operation.
    }
}
function Write-ModWarning([string]$Message){
    Write-ModLog $Message 'WARN'
    if($script:ModGuiEnabled){Add-ModGuiNote ('Warning: '+$Message)}else{Write-Warning $Message}
}
function Join-ModSessionLog {
    $existing=$env:TAE_ROSTER_SESSION_LOG
    if([string]::IsNullOrWhiteSpace($existing)){return}
    try{
        $dir=[IO.Path]::GetFullPath((Join-Path $script:ModRoot 'logs')).TrimEnd('\')
        $file=[IO.Path]::GetFullPath($existing)
        if([IO.Path]::GetFullPath((Split-Path -Parent $file)).TrimEnd('\') -ine $dir){return}
        if([IO.Path]::GetFileName($file) -cnotmatch '^Launcher_[0-9]{8}_[0-9]{6}_[a-f0-9]{8}\.log$'){return}
        if(!(Test-Path -LiteralPath $file -PathType Leaf)){return}
        $script:ModLogPath=$file
        Write-ModLog "Attached setup process; mod v$script:ModVersion."
    }catch{}
}
function Start-ModSessionLog {
    try{
        $dir=Join-Path $script:ModRoot 'logs'
        [void](New-Item -ItemType Directory -Path $dir -Force)
        $stamp=(Get-Date).ToString('yyyyMMdd_HHmmss')
        $name='Launcher_'+$stamp+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)+'.log'
        $script:ModLogPath=Join-Path $dir $name
        $stream=[IO.File]::Open($script:ModLogPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read)
        $stream.Dispose()
        $env:TAE_ROSTER_SESSION_LOG=$script:ModLogPath
        [IO.File]::WriteAllText((Join-Path $dir 'latest-log.txt'),$name,(New-Object System.Text.UTF8Encoding($false)))
        Write-ModLog "Launcher session started; mod v$script:ModVersion; PowerShell $($PSVersionTable.PSVersion)."
        Write-ModLog 'Diagnostic log records launcher actions, counts, messages and process results; no raw game save dumps.'
    }catch{
        $script:ModLogPath=$null
        Remove-Item Env:\TAE_ROSTER_SESSION_LOG -ErrorAction SilentlyContinue
        Write-Warning 'Troubleshooting log could not be created. Launcher remains available.'
    }
}
function Open-ModSessionLog {
    if(!$script:ModLogPath -or !(Test-Path -LiteralPath $script:ModLogPath -PathType Leaf)){
        Show-Note 'No session log is available.'
        return
    }
    Write-ModLog 'User opened this session log.'
    Show-Note ('Log file: logs\'+[IO.Path]::GetFileName($script:ModLogPath))
    try{Start-Process -FilePath 'notepad.exe' -ArgumentList ('"'+$script:ModLogPath+'"') -ErrorAction Stop}
    catch{Show-Note 'Could not open Notepad. Open the displayed file in the mod logs folder manually.'}
}
