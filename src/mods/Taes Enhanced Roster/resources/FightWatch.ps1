# Keeps the save from right before each career fight while Bruisers runs and the launcher is closed.
# It has no window, only copies saves into backups\cheats, and stops by itself. See Watch-ModFights.
param([Parameter(Mandatory=$true)][string]$GameRoot)
$ErrorActionPreference='Stop'
Remove-Item Env:\TAE_ROSTER_GUI -ErrorAction SilentlyContinue
$mutex=$null;$owned=$false
try{
    $mutex=[Threading.Mutex]::new($false,'Local\TaeRosterFightWatch')
    # One at a time. An earlier one may be about to stop.
    try{$owned=$mutex.WaitOne(30000)}catch [Threading.AbandonedMutexException]{$owned=$true}
    if(!$owned){exit 0}
    . (Join-Path $PSScriptRoot 'SetupUI.ps1')
    . (Join-Path $PSScriptRoot 'GameControl.ps1')
    . (Join-Path $PSScriptRoot 'CheatCore.ps1')
    . (Join-Path $PSScriptRoot 'CareerTools.ps1')
    Write-ModLog 'Rematch: still saving the moment before each fight while Bruisers runs.'
    $why=Watch-ModFights $GameRoot
    Write-ModLog ('Rematch: stopped watching. '+$why+'.')
}catch{if(Get-Command Write-ModLog -ErrorAction SilentlyContinue){Write-ModLog ('Rematch watch: '+$_.Exception.Message) 'WARN'}}
finally{if($owned){$mutex.ReleaseMutex()};if($null -ne $mutex){$mutex.Dispose()}}
