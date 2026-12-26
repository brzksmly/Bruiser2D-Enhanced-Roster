# Synthetic test: never reads the real game's folders or saves.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'StarterBoxers.ps1')
function Assert-Test([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('BruiserStartersTest-'+[Guid]::NewGuid().ToString('N'))
function New-TestFolder([string]$Name){
    $root=Join-Path $fixture $Name
    [void][IO.Directory]::CreateDirectory((Join-Path $root 'CustomBoxers'))
    return $root
}
function Put-Profile([string]$Path,$Row){[IO.File]::WriteAllText($Path,(ConvertTo-Json -InputObject $Row -Depth 100))}
try{
    $root=New-TestFolder 'Fresh'
    $folder=Join-Path $root 'CustomBoxers'
    $sentinel=Join-Path $root 'private-save.txt'
    [IO.File]::WriteAllText($sentinel,'private sentinel')
    $result=Initialize-ModStarterBoxers $root
    Assert-Test ($result.added.Count -eq 2 -and $result.kept.Count -eq 0) 'Fresh installation should create both boxers.'
    $rows=@(Get-CreatorInventory $folder)
    Assert-Test ($rows.Count -eq 2 -and $rows.row.nameID -contains 'Jake Paul (Created)' -and $rows.row.nameID -contains 'Kimbo Slice (Created)') 'Created boxer inventory mismatch.'
    foreach($entry in $rows){
        Assert-Test ($entry.hash -ceq (Get-ModFileSHA256 (Join-Path (Join-Path $PSScriptRoot 'Examples') $entry.file))) 'Starter copy does not match source.'
    }
    $jake=Join-Path $folder 'Jake_Paul_Created.json'
    Remove-Item -LiteralPath $jake -Force
    $result=Initialize-ModStarterBoxers $root
    Assert-Test ($result.alreadyInitialized -and !(Test-Path -LiteralPath $jake)) 'Deleted starter was re-created.'
    Assert-Test ([IO.File]::ReadAllText($sentinel) -ceq 'private sentinel') 'Unrelated private file changed.'

    $root=New-TestFolder 'Existing'
    $folder=Join-Path $root 'CustomBoxers'
    $row=Get-CreatorTemplate;$row.nameID='Kimbo Slice (Created)';$row.skill[0]=21
    $existing=Join-Path $folder 'My_Kimbo.json'
    Put-Profile $existing $row
    $before=Get-ModFileSHA256 $existing
    $result=Initialize-ModStarterBoxers $root
    Assert-Test ($result.kept.Count -eq 1 -and $result.added.Count -eq 1) 'Existing same-name boxer must be skipped.'
    Assert-Test ((Get-ModFileSHA256 $existing) -ceq $before) 'Existing custom boxer overwritten.'
    Assert-Test (!(Test-Path -LiteralPath (Join-Path $folder 'Kimbo_Slice_Created.json'))) 'Duplicate Kimbo filename created.'

    $root=New-TestFolder 'Collision'
    $folder=Join-Path $root 'CustomBoxers'
    $row=Get-CreatorTemplate;$row.nameID='A different boxer'
    $existing=Join-Path $folder 'Jake_Paul_Created.json'
    Put-Profile $existing $row
    $before=Get-ModFileSHA256 $existing
    $result=Initialize-ModStarterBoxers $root
    Assert-Test ($result.skipped.Count -eq 1 -and $result.added.Count -eq 1) 'Occupied starter filename should be skipped.'
    Assert-Test ((Get-ModFileSHA256 $existing) -ceq $before) 'Occupied filename overwritten.'

    $root=New-TestFolder 'Invalid'
    $folder=Join-Path $root 'CustomBoxers'
    [IO.File]::WriteAllText((Join-Path $folder 'Broken.json'),'not JSON')
    $threw=$false;try{[void](Initialize-ModStarterBoxers $root)}catch{$threw=$true}
    Assert-Test ($threw -and !(Test-Path -LiteralPath (Join-Path $root 'starter-boxers-v1.flag')) -and @(Get-ChildItem -LiteralPath $folder -Filter '*.json').Count -eq 1) 'Invalid folder should stop before copying or marking.'
    Remove-Item -LiteralPath (Join-Path $folder 'Broken.json')
    $result=Initialize-ModStarterBoxers $root
    Assert-Test ($result.added.Count -eq 2) 'Retry after fixing the folder failed.'

    $root=New-TestFolder 'Cap'
    $folder=Join-Path $root 'CustomBoxers'
    $rows=@()
    for($i=0;$i -lt 199;$i++){
        $row=Get-CreatorTemplate;$row.nameID="Synthetic Boxer $i";$rows+=$row
    }
    Put-Profile (Join-Path $folder 'Bulk.json') $rows
    $result=Initialize-ModStarterBoxers $root
    Assert-Test ($result.added.Count -eq 1 -and $result.skipped.Count -eq 1 -and @(Get-CreatorInventory $folder).Count -eq 200) 'Starter copy exceeded safety cap.'
    Write-Host 'PASS: created starters, same-name and filename conflicts, deleted profile respected, malformed folder retry, cap and unrelated data preservation.' -ForegroundColor Green
}finally{
    if(Test-Path -LiteralPath $fixture){Remove-Item -LiteralPath $fixture -Recurse -Force}
}
