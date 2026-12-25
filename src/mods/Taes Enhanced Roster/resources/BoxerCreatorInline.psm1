# Persistent in-process editor scope. Reuses the standalone creator's controls and validator.
param([string]$InstallRoot,[object]$InlineHost,[object]$Owner,[object]$InlineState)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'BoxerCreator.ps1') -InstallRoot $InstallRoot -Inline -InlineHost $InlineHost -Owner $Owner -InlineState $InlineState
Export-ModuleMember -Function Test-ModInlineCreatorDirty,Confirm-ModInlineCreatorDiscard,Open-ModInlineCreatorProfile,Close-ModInlineCreator
