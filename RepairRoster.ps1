$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot 'SetupUI.ps1')
function Pick-File([string]$Title,[string]$Filter,[string]$FileName) {
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = $Title
    $dlg.Filter = $Filter
    $dlg.FileName = $FileName
    $dlg.CheckFileExists = $true
    $dlg.Multiselect = $false
    try {
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
        return $dlg.FileName
    } finally { $dlg.Dispose() }
}
function Get-SHA([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}
function Repair-Export {
    $path = Pick-File 'Choose a freshly exported Bruisers roster JSON' 'JSON roster (*.json)|*.json' ''
    if (!$path) { Write-Host 'Cancelled.'; return }
    $raw = [IO.File]::ReadAllText($path)
    $parsed = ConvertFrom-Json -InputObject $raw
    if (!$parsed) { throw 'This is not a valid roster JSON.' }
    $rows = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'roster-names.json')))
    $map = @{}
    foreach ($row in $rows) {
        $map[$row.original] = $row.fullName
        $map[$row.gameName] = $row.fullName
    }
    # Match nameID JSON strings only; do not reserialize fighter attributes or records.
    $pattern = '("nameID"\s*:\s*)("(?:[^"\\]|\\.)*")'
    $matches = [regex]::Matches($raw,$pattern)
    if ($matches.Count -lt 10) { throw 'This does not look like a full exported Bruisers roster. Export it through the roster editor first.' }
    $result = [regex]::Replace($raw,$pattern, {
        param($m)
        $old = ConvertFrom-Json -InputObject $m.Groups[2].Value
        if ($map.ContainsKey($old) -and $map[$old] -cne $old) {
            return $m.Groups[1].Value + (ConvertTo-Json -InputObject ([string]$map[$old]) -Compress)
        }
        return $m.Value
    })
    # Ensure the edited JSON is valid and original stays untouched.
    $test = ConvertFrom-Json -InputObject $result
    if (!$test) { throw 'The edited JSON failed validation. Nothing has been saved.' }
    if ($result -ceq $raw) {
        Write-Host 'No recognized fictional names were found. Your file is unchanged.' -ForegroundColor Yellow
        Write-Host 'Try exporting the original/current roster from the game first.'
        return
    }
    $dir = Split-Path -Parent $path
    $out = Join-Path $dir (([IO.Path]::GetFileNameWithoutExtension($path)) + '_Tae_RealNames.json')
    if (Test-Path -LiteralPath $out) { $out = Join-Path $dir ('Tae_RealNames_' + [DateTime]::Now.ToString('yyyyMMdd_HHmmss') + '.json') }
    [IO.File]::WriteAllText($out,$result,(New-Object System.Text.UTF8Encoding($false)))
    Write-Host 'Created a separate full-name roster:' -ForegroundColor Green
    Write-Host $out
    Write-Host 'Import that new file through the in-game roster editor, then save the roster.'
}

try { Show-Page 'Repair Exported Roster'; Repair-Export } catch { Write-Host ("ERROR: " + $_.Exception.Message) -ForegroundColor Red; exit 1 }
