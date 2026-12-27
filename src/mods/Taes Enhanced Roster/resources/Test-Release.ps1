# Run with Windows PowerShell 5.1 -NoProfile -STA. No installed game needed.
$ErrorActionPreference='Stop'
$tests=@('Test-GuiLauncher.ps1','Test-BoxerCreator.ps1','Test-CmdCreator.ps1','Test-Cheats.ps1','Test-CareerTools.ps1','Test-HolidayPack.ps1','Test-FolderSync.ps1','Test-MenuVersion.ps1','Test-UpdateCheck.ps1','Test-MigrationUpdate.ps1','Test-StarterBoxers.ps1','Test-CareerCompatibility.ps1')
foreach($test in $tests){
    Write-Host ("Checking "+$test) -ForegroundColor Cyan
    $file=Join-Path $PSScriptRoot $test
    $extra=@()
    if($test -eq 'Test-GuiLauncher.ps1'){$extra=@('-TestInline')}
    & (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File $file @extra
    if($LASTEXITCODE -ne 0){throw "Release test failed: $test (exit $LASTEXITCODE)"}
}
Write-Host 'All synthetic Windows release checks passed. Live gameplay testing is still separate.' -ForegroundColor Green
