# A temporary local receipt ties a successful folder load to the exact
# game-created settings file and verified fighter slots. No roster writes
# are performed by the launch verification functions.
function Write-FolderLoadReceipt([string]$ReceiptPath,[string]$BackupDir,[string]$Target,$Expected){
    if([string]::IsNullOrWhiteSpace($ReceiptPath)){return}
    $full=[IO.Path]::GetFullPath($ReceiptPath)
    $parent=[IO.Path]::GetFullPath((Split-Path -Parent $full)).TrimEnd('\')
    $allowed=[IO.Path]::GetFullPath($BackupDir).TrimEnd('\')
    if($parent -ine $allowed -or [IO.Path]::GetFileName($full) -cnotmatch '^folder-launch-[a-f0-9]{32}\.json$'){
        throw 'Invalid launcher receipt path.'
    }
    $slots=@()
    foreach($row in $Expected){
        $slots+=[pscustomobject]@{name=[string]$row.nameID;id=[string]$row.customID;skill=@($row.skill)}
    }
    $receipt=[pscustomobject]@{format=1;target=[IO.Path]::GetFullPath($Target);slots=$slots;count=$slots.Count}
    $json=ConvertTo-Json -InputObject $receipt -Compress -Depth 100
    $bytes=[Text.Encoding]::UTF8.GetBytes($json)
    $stream=[IO.File]::Open($full,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush()}finally{$stream.Dispose()}
    Write-ModLog "Folder launch receipt created for $($slots.Count) saved slots."
}
function Assert-FolderLaunchReceipt($Receipt){
    if($null -eq $Receipt -or $Receipt.format -ne 1 -or $Receipt.count -le 0 -or $Receipt.count -gt 200 -or @($Receipt.slots).Count -ne $Receipt.count){
        throw 'Invalid or incomplete folder load receipt.'
    }
    $target=[IO.Path]::GetFullPath([string]$Receipt.target)
    $allowed=@(Get-SettingsTargets | ForEach-Object {[IO.Path]::GetFullPath($_.path)})
    if($allowed -notcontains $target){throw 'Launch receipt points to an unrecognized game settings file.'}
    if(!(Test-Path -LiteralPath $target -PathType Leaf)){throw 'The verified saved settings file is missing.'}
    $saved=Get-RosterToken (Read-PreservedText $target).text
    if($null -eq $saved -or $saved.rows.Count -ne $Receipt.count){throw 'Saved Custom roster count changed after loading.'}
    for($i=0;$i -lt $saved.rows.Count;$i++){
        $current=$saved.rows[$i];$expected=$Receipt.slots[$i]
        if([string]$current.nameID -cne [string]$expected.name -or [string]$current.customID -cne [string]$expected.id){
            throw 'Saved Custom fighter slots changed after loading.'
        }
        if($current.skill -isnot [array] -or @($expected.skill).Count -ne $current.skill.Length){throw 'Saved Custom fighter skills changed after loading.'}
        for($j=0;$j -lt $current.skill.Length;$j++){
            if([double]$current.skill[$j] -ne [double]$expected.skill[$j]){throw 'Saved Custom fighter skill values changed after loading.'}
        }
    }
}
function Wait-FolderLaunchReady([string]$GameRoot,$Receipt){
    # The user's proven workflow runs option 3, then 5. Recheck the exact
    # settings during a settling window before reusing the option-5 action.
    Show-Page 'Step 2 Of 2: Start / Restart Bruisers'
    Show-Note "Checking $($Receipt.count) saved Custom fighters before launching. Waiting at least 5 seconds for Steam/settings activity."
    $stable=0;$lastHash=$null
    for($i=0;$i -lt 20;$i++){
        if(@(Get-BruisersProcesses $GameRoot).Count -gt 0){throw 'Bruisers reopened before launch verification. Save and close it normally; no settings will be rewritten.'}
        Assert-FolderLaunchReceipt $Receipt
        $hash=(Get-FileHash -LiteralPath $Receipt.target -Algorithm SHA256).Hash
        if($hash -eq $lastHash){$stable++}else{$stable=0;$lastHash=$hash}
        if($stable -ge 5){Show-OK "Saved roster is stable: $($Receipt.count) Custom fighters.";return $true}
        Start-Sleep -Seconds 1
    }
    Write-ModWarning 'Settings did not settle in 20 seconds. Wait for Steam Cloud and use options 3 then 5 if needed.'
    return $false
}
