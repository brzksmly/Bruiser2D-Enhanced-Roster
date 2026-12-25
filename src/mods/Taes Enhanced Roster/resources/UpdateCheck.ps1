# Read-only, bounded background worker. Never installs or executes downloads.
param([string]$ConfigPath=(Join-Path $PSScriptRoot 'update-config.json'),[string]$VersionPath=(Join-Path $PSScriptRoot 'mod-version.txt'),[string]$ResultPath='')
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
. (Join-Path $PSScriptRoot 'UpdateCore.ps1')
try{
    $config=Get-ModUpdateConfiguration $ConfigPath
    $version=([IO.File]::ReadAllText($VersionPath)).Trim()
    [void](ConvertTo-ModUpdateVersion $version)
    if(!$config.repository){
        $result=New-ModUpdateResult 'NotConfigured' 'GitHub updates are not configured in this build. The rest of the launcher is available.'
    }else{
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        $endpoint='https://api.github.com/repos/'+$config.repository+'/releases/latest'
        $headers=@{'Accept'='application/vnd.github+json';'User-Agent'='Taes-Enhanced-Roster';'X-GitHub-Api-Version'='2022-11-28'}
        try{
            $latest=Invoke-RestMethod -UseBasicParsing -Method Get -Uri $endpoint -Headers $headers -TimeoutSec 10 -MaximumRedirection 0 -ErrorAction Stop
            $result=Get-ModUpdateResult $latest $version $config.repository
        }catch{
            $status=0;try{$status=[int]$_.Exception.Response.StatusCode}catch{}
            if($status -eq 404){$result=New-ModUpdateResult 'Unavailable' 'No public stable GitHub release was found.'}
            elseif($status -in @(403,429)){$result=New-ModUpdateResult 'Unavailable' 'GitHub refused or rate-limited the update check. Try later.'}
            else{$result=New-ModUpdateResult 'Unavailable' 'Could not verify the latest release. Check your internet connection and try again.'}
        }
    }
}catch{
    $result=New-ModUpdateResult 'Unavailable' 'Update configuration or installed version could not be verified.'
}
if($ResultPath){
    # Publish a complete UTF-8 response atomically. The dashboard does not
    # depend on console encoding, redirected stdout, or Process.ExitCode.
    Write-ModUpdateResultFile $ResultPath $result
}else{
    # Keep the original standalone PowerShell diagnostic interface.
    $result | ConvertTo-Json -Compress -Depth 3
}
