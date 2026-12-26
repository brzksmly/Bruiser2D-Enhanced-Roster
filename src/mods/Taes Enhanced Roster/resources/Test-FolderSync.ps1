# Synthetic Update Folder rule tests. No game, settings or profiles are used.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'FolderOwnership.ps1')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
function Write-ModLog([string]$Message,[string]$Level){}
function Show-Page([string]$Title){}
function Show-Note([string]$Message){$script:shown+=$Message}
function Read-Choice([string]$Prompt,$Allowed,[string]$Default){$script:asked++;Assert-Test ($Default -eq 'N') 'Deleting must not be the default.';return $script:answer}
function New-Row([string]$Name,[string]$Id,[int]$Skin=1){[pscustomobject]@{nameID=$Name;skinCol=$Skin;customID=$Id}}
function New-State{[pscustomobject]@{entries=@();ids=@{};changed=$false}}
function Get-Names($Plan){return (@($Plan.remove | ForEach-Object {$_.name}) -join ',')}
$protected=Get-FolderBaseNames
Assert-Test ($protected.ContainsKey('Kimbo Slice') -and !$protected.ContainsKey('Santa Claus')) 'Built-in names changed.'
$rows=@((New-Row 'Kimbo Slice' '2026-12-24-1-1-1-100001'),(New-Row 'In Folder' '2026-12-24-1-1-1-100002'),(New-Row 'Green Grinch' '2026-12-24-1-1-1-100003'),(New-Row 'Made In Game' 'game-id'),(New-Row 'In Folder Edited' '2026-12-24-1-1-1-100004' 2))
$base=[pscustomobject]@{rows=$rows;value=(ConvertTo-Json -InputObject $rows -Compress)}
$profiles=@('In Folder','In Folder Edited' | ForEach-Object {[pscustomobject]@{row=[pscustomobject]@{nameID=$_;skinCol=1};file='x.json'}})
$script:asked=0;$script:answer='Y';$script:shown=@()
$plan=Get-FolderSyncPlan $base $profiles (New-State) $protected @{} $true
Assert-Test ((Get-Names $plan) -ceq 'Green Grinch,Made In Game' -and $script:asked -eq 1) 'Wrong boxers selected for deletion.'
Assert-Test ($script:shown -contains 'Delete: Green Grinch' -and $script:shown -contains 'Delete: Made In Game') 'The list was not shown.'
Assert-Test (@($plan.adopt).Count -eq 1 -and $plan.adopt[0].nameID -ceq 'In Folder') 'Exact match was not recorded.'
$left=Remove-FolderSlots $base $plan.remove
Assert-Test ((@($left.rows | ForEach-Object {$_.nameID}) -join ',') -ceq 'Kimbo Slice,In Folder,In Folder Edited' -and @(ConvertFrom-Json -InputObject $left.value | ForEach-Object {$_}).Count -eq 3) 'Wrong boxers were deleted.'
$script:answer='N'
Assert-Test (@((Get-FolderSyncPlan $base $profiles (New-State) $protected @{} $true).remove).Count -eq 0) 'No did not keep the boxers.'
$script:asked=0
Assert-Test (@((Get-FolderSyncPlan $base $profiles (New-State) $protected @{} $false).remove).Count -eq 0 -and $script:asked -eq 0) 'Install must never delete boxers.'
$own=[pscustomobject]@{rows=@($rows[3]);value='[]'};$script:answer='Y'
Assert-Test (@((Get-FolderSyncPlan $own @() (New-State) $protected @{} $true).remove).Count -eq 0 -and $script:asked -eq 0) 'The whole list must not be emptied.'
$clean=[pscustomobject]@{rows=@($rows[0],$rows[1]);value='[]'}
[void](Get-FolderSyncPlan $clean $profiles (New-State) $protected @{} $true)
Assert-Test ($script:asked -eq 0) 'Asked with nothing to delete.'
Write-Host 'PASS: Update Folder keeps the built-in roster and folder boxers, deletes the rest once confirmed, and keeps everything on No.' -ForegroundColor Green
