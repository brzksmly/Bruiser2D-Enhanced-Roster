# Serialize launcher operations across visual workers and the legacy console
# in the same Windows login session. Underlying scripts still verify hashes.
function Invoke-ModExclusiveAction([scriptblock]$Operation){
    $mutex=$null
    $owned=$false
    try{
        $mutex=[System.Threading.Mutex]::new($false,'Local\BruiserEnhancedRosterAction')
        try{$owned=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owned=$true}
        if(!$owned){throw 'Another Tae''s Enhanced Bruiser2D action is running. Finish or cancel it before trying again.'}
        & $Operation
    }finally{
        if($owned -and $null -ne $mutex){$mutex.ReleaseMutex()}
        if($null -ne $mutex){$mutex.Dispose()}
    }
}
