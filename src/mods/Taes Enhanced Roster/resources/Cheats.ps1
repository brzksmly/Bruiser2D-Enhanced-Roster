param([Parameter(Mandatory=$true)][string]$GameRoot,[Parameter(Mandatory=$true)][ValidateSet('cashAdd','cashLose','cashUndo','skillAdd','skillLose','skillUndo','potentialUnlock','potentialUndo','mobCalm','mobUndo','ageMineOn','ageMineOff','ageOthersOn','ageOthersOff','heal','backup','restore','rematch','rematchUndo','look','lookUndo')][string]$Action,[string]$Slot='',[double]$Amount=0,[string]$Boxer='')
$ErrorActionPreference='Stop'
Remove-Item Env:\TAE_ROSTER_GUI -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
. (Join-Path $PSScriptRoot 'GameControl.ps1')
. (Join-Path $PSScriptRoot 'CheatCore.ps1')
. (Join-Path $PSScriptRoot 'HolidayCore.ps1')
. (Join-Path $PSScriptRoot 'CareerTools.ps1')
. (Join-Path $PSScriptRoot 'BoxerFolder.ps1')
. (Join-Path $PSScriptRoot 'BoxerCreatorCore.ps1')
. (Join-Path $PSScriptRoot 'ActionLock.ps1')
if(!$script:ModLogPath){Start-ModSessionLog}
function Set-ModAgePause([string]$Group,[bool]$On){
    if($On -and $Group -eq 'ageMine'){
        $career=Open-ModCareer $GameRoot $Slot
        if($career.info.age -lt 17){throw 'Your boxer must be 17 or older. The game only lets you turn pro at 17.'}
    }
    [void](Set-ModGameEdit $GameRoot $Group $On)
    $who='Your age is';if($Group -eq 'ageOthers'){$who='The other fighters'' ages are'}
    if($On){return "$who paused in every career on this PC."}
    return "$who no longer paused. Birthdays start again at the next new year."
}
try{
    $result=Invoke-ModExclusiveAction {switch($Action){
        'cashAdd'{Set-ModCareerValue $GameRoot $Slot 'cash' 'Add' $Amount}
        'cashLose'{Set-ModCareerValue $GameRoot $Slot 'cash' 'Lose'}
        'cashUndo'{Set-ModCareerValue $GameRoot $Slot 'cash' 'Undo'}
        'skillAdd'{Set-ModCareerValue $GameRoot $Slot 'skillPoints' 'Add' $Amount}
        'skillLose'{Set-ModCareerValue $GameRoot $Slot 'skillPoints' 'Lose'}
        'skillUndo'{Set-ModCareerValue $GameRoot $Slot 'skillPoints' 'Undo'}
        'potentialUnlock'{Set-ModPotential $GameRoot $Slot 'Unlock'}
        'potentialUndo'{Set-ModPotential $GameRoot $Slot 'Undo'}
        'ageMineOn'{Set-ModAgePause 'ageMine' $true}
        'ageMineOff'{Set-ModAgePause 'ageMine' $false}
        'ageOthersOn'{Set-ModAgePause 'ageOthers' $true}
        'ageOthersOff'{Set-ModAgePause 'ageOthers' $false}
        'heal'{Invoke-ModCareerHeal $GameRoot $Slot}
        'mobCalm'{Set-ModMob $GameRoot $Slot 'Calm'}
        'mobUndo'{Set-ModMob $GameRoot $Slot 'Undo'}
        'backup'{Save-ModCareerBackup $GameRoot $Slot}
        'restore'{Restore-ModCareerBackup $GameRoot $Slot}
        'rematch'{Invoke-ModRematch $GameRoot $Slot}
        'rematchUndo'{Undo-ModRematch $GameRoot $Slot}
        'look'{
            $rows=@(Get-CreatorInventory (Join-Path $GameRoot 'mods\Taes Enhanced Roster\CustomBoxers') | Where-Object {[string]$_.row.nameID -ceq $Boxer})
            if($rows.Count -ne 1){throw 'That boxer is no longer in CustomBoxers. Pick another one.'}
            Import-ModCareerLook $GameRoot $Slot $rows[0].row
        }
        'lookUndo'{Undo-ModCareerLook $GameRoot $Slot}
    }}
    Write-ModLog ([string]$result) 'OK'
    exit 0
}catch{Write-ModLog ('Action stopped: '+$_.Exception.Message) 'WARN';Write-Warning $_.Exception.Message;exit 1}
