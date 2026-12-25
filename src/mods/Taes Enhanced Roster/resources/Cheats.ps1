param([Parameter(Mandatory=$true)][string]$GameRoot,[Parameter(Mandatory=$true)][ValidateSet('cashOn','cashOff','cashKeep','skillOn','skillOff','skillKeep','staminaOn','staminaOff')][string]$Action,[string]$Slot='')
$ErrorActionPreference='Stop'
Remove-Item Env:\TAE_ROSTER_GUI -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'GameControl.ps1')
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
. (Join-Path $PSScriptRoot 'ActionLock.ps1')
if(!$script:ModLogPath){Start-ModSessionLog}
try{
    $result=Invoke-ModExclusiveAction {switch($Action){
        'cashOn'{Invoke-ModCareerCheat $GameRoot $Slot 'cash' $true}
        'cashOff'{Invoke-ModCareerCheat $GameRoot $Slot 'cash' $false}
        'cashKeep'{Clear-ModCareerCheatReceipt $GameRoot $Slot 'cash'}
        'skillOn'{Invoke-ModCareerCheat $GameRoot $Slot 'skillPoints' $true}
        'skillOff'{Invoke-ModCareerCheat $GameRoot $Slot 'skillPoints' $false}
        'skillKeep'{Clear-ModCareerCheatReceipt $GameRoot $Slot 'skillPoints'}
        'staminaOn'{Invoke-ModStaminaCheat $GameRoot $true}
        'staminaOff'{Invoke-ModStaminaCheat $GameRoot $false}
    }}
    Write-ModLog ([string]$result) 'OK'
    exit 0
}catch{Write-ModLog ('Cheat action stopped: '+$_.Exception.Message) 'WARN';Write-Warning $_.Exception.Message;exit 1}
