function Restore-ProjectTransaction([string]$Root) {
    Assert-LocalDirectory $Root
    $journalRef = "$script:Journal/journal.json"
    $raw = Read-LocalBytes (Get-ContainedPath $Root $journalRef)
    $journal = ConvertFrom-Bytes $raw
    if ($journal.schemaVersion -ne 1 -or $journal.lockToken -cnotmatch '^[a-f0-9]{32}$' -or
        $journal.entries.Count -lt 1 -or $journal.entries.Count -gt 1024) { throw 'RECOVERY_JOURNAL_INVALID' }

    $lockPath = Get-ContainedPath $Root $script:Lock
    if ([IO.File]::Exists($lockPath)) {
        try { $orphan = [IO.File]::Open($lockPath,'Open','Read','None') }
        catch [IO.IOException] { throw 'PROJECT_BUSY_OR_LOCK_IO_ERROR' }
        try {
            if ($orphan.Length -ne 32) { throw 'RECOVERY_LOCK_MISMATCH' }
            $bytes = [byte[]]::new(32)
            if ($orphan.Read($bytes,0,32) -ne 32 -or
                [Text.Encoding]::ASCII.GetString($bytes) -cne $journal.lockToken) { throw 'RECOVERY_LOCK_MISMATCH' }
        } finally { $orphan.Dispose() }
        Remove-ProjectLock $Root $journal.lockToken
    }

    $lease = Get-LockToken $Root
    try {
        if ((Get-ExistingDigest $Root $journalRef) -cne (Get-Digest $raw)) { throw 'RECOVERY_JOURNAL_CHANGED' }
        $seen = @{}
        $parents = @{}
        $files = [Collections.Generic.List[string]]::new()
        $files.Add($journalRef)
        $pending = [Collections.Generic.List[object]]::new()
        $fullyApplied = $true
        for ($i=0; $i -lt $journal.entries.Count; $i++) {
            $entry = $journal.entries[$i]
            $ref = [string]$entry.ref
            if ($seen.ContainsKey($ref) -or
                (!(Test-OwnedRef $ref) -and
                 $ref -cnotin @($script:Inventory,$script:Configuration,'.gitignore') -and
                 $ref -cnotin $script:Guides) -or
                (!$entry.before -and $null -ne $entry.before) -or
                ($entry.before -and $entry.before -cnotmatch '^[a-f0-9]{64}$') -or
                $entry.after -cnotmatch '^[a-f0-9]{64}$' -or $entry.after -ceq $entry.before -or
                $entry.staged -cne "$script:Journal/new-$i.bin" -or
                $entry.backup -cne "$script:Journal/old-$i.bin") { throw 'RECOVERY_ENTRY_INVALID' }
            $seen.Add($ref,$true)
            $files.Add($entry.staged)
            $files.Add($entry.backup)
            $components = $ref.Split('/')
            for ($depth=1; $depth -lt $components.Count; $depth++) {
                $parents[($components[0..($depth-1)] -join '/')] = $true
            }
            $actual = Get-ExistingDigest $Root $ref
            if ($actual -ceq $entry.after) { $pending.Add($entry) }
            elseif ($actual -ceq $entry.before) { $fullyApplied = $false }
            else { throw "RECOVERY_CONTENT_CONFLICT $ref" }
        }
        foreach ($directory in $journal.directories) {
            if (!$parents.ContainsKey([string]$directory)) { throw 'RECOVERY_DIRECTORY_INVALID' }
            [void](Get-ContainedPath $Root $directory)
        }
        if (!$fullyApplied) {
            foreach ($entry in $pending) {
                if ($entry.before -and (Get-ExistingDigest $Root $entry.backup) -cne $entry.before) {
                    throw "RECOVERY_BACKUP_CONFLICT $($entry.ref)"
                }
            }
            for ($i=$pending.Count-1; $i -ge 0; $i--) {
                $entry = $pending[$i]
                if ((Get-ExistingDigest $Root $entry.ref) -cne $entry.after) { throw "RECOVERY_CONTENT_CHANGED $($entry.ref)" }
                $destination = Get-ContainedPath $Root $entry.ref
                if ($entry.before) {
                    [IO.File]::Replace((Get-ContainedPath $Root $entry.backup),$destination,[NullString]::Value)
                } else { [IO.File]::Delete($destination) }
            }
            foreach ($directory in ($journal.directories | Sort-Object Length -Descending)) {
                $path = Get-ContainedPath $Root $directory
                if ([IO.Directory]::Exists($path) -and ![IO.Directory]::EnumerateFileSystemEntries($path).GetEnumerator().MoveNext()) {
                    [IO.Directory]::Delete($path)
                }
            }
        }
        Remove-Stage $Root ($files.ToArray())
        "RECOVERY_OK committed=$fullyApplied"
    } finally {
        $lease.Stream.Dispose()
        Remove-ProjectLock $Root $lease.Token
    }
}
