function ConvertTo-PathKey([string]$Entry) {
    $entry = [Environment]::ExpandEnvironmentVariables($Entry.Trim().Trim('"'))
    if (!$entry -or ![IO.Path]::IsPathRooted($entry)) { return $entry }
    try { [IO.Path]::GetFullPath($entry).TrimEnd('\','/') } catch { $entry }
}

function Show-LauncherStatus([string]$Bin) {
    $entry = ConvertTo-PathKey $Bin
    $userPath = [Environment]::GetEnvironmentVariable('Path','User')
    $registered = @($userPath -split ';' | Where-Object { (ConvertTo-PathKey $_) -ieq $entry }).Count
    $commands = @(Get-Command specflow -All -ErrorAction SilentlyContinue)
    $matches = @(
        foreach ($ext in $env:PATHEXT.Split(';')) {
            $cwdCandidate = Join-Path (Get-Location).ProviderPath "specflow$ext"
            if ([IO.File]::Exists($cwdCandidate)) { $cwdCandidate }
        }
        foreach ($command in $commands) {
            if ($command.CommandType -eq 'Application') { $command.Source }
            else { Write-Host "POWERSHELL_CANDIDATE $($command.CommandType) $($command.Name)" }
        }
    )
    $expected = Join-Path $Bin 'specflow.cmd'
    if ($registered -eq 1) { Write-Host "USER_PATH_OK $Bin" }
    else { Write-Host "USER_PATH_ENTRIES $registered" }
    foreach ($match in $matches) { Write-Host "CMD_CANDIDATE $match" }
    if (!$matches.Count -or $matches[0] -ine $expected) { Write-Host "CMD_RESOLUTION_CONFLICT expected=$expected" }
    $registered -eq 1 -and $matches.Count -gt 0 -and $matches[0] -ieq $expected
}

function Set-LauncherRegistration([string]$Bin,[bool]$Install) {
    Assert-LocalDirectory $Bin
    $pathKey = ConvertTo-PathKey $Bin
    $receiptId = Get-Digest ($script:Utf8.GetBytes($pathKey.ToUpperInvariant()))
    $mutex = [Threading.Mutex]::new($false,'Local\SpecFlowSkillUserPath')
    $locked = $false
    try {
        try { $locked = $mutex.WaitOne(5000) } catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { throw 'PATH_BUSY' }
        $environment = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
        $receipt = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\SpecFlowSkill\LauncherPath')
        try {
            $option = [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
            $raw = $environment.GetValue('Path',$null,$option)
            $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
            if ($null -ne $raw) {
                $kind = $environment.GetValueKind('Path')
                if ($kind -notin @('String','ExpandString')) { throw 'USER_PATH_TYPE_UNSUPPORTED' }
            }
            $owned = $receipt.GetValue($receiptId,$null,$option)
            $entries = @(([string]$raw).Split(';'))
            $matching = @($entries | Where-Object { (ConvertTo-PathKey $_) -ieq $pathKey })
            if ($matching.Count -gt 1) { throw 'USER_PATH_DUPLICATE' }
            if ($Install) {
                if ($matching.Count) { "USER_PATH_ALREADY_REGISTERED $Bin"; return }
                if ($owned) { throw 'USER_PATH_RECEIPT_CONFLICT' }
                $newPath = $Bin
                if ($raw) { $newPath = "$raw;$Bin" }
                if ($newPath.Length -ge 32767) { throw 'USER_PATH_TOO_LONG' }
                $owned = ConvertTo-Json -Compress @{ entry=$Bin; previousKind=[string]$kind; existed=($null -ne $raw) }
                if ($environment.GetValue('Path',$null,$option) -cne $raw) { throw 'USER_PATH_CHANGED' }
                $receipt.SetValue($receiptId,$owned,'String')
                try { $environment.SetValue('Path',$newPath,$kind) }
                catch { $receipt.DeleteValue($receiptId,$false); throw }
                "USER_PATH_REGISTERED $Bin"
            } else {
                if (!$owned) { 'USER_PATH_NOT_OWNED'; return }
                $info = $owned | ConvertFrom-Json
                if ($matching.Count -ne 1 -or $matching[0] -cne $info.entry -or $kind.ToString() -cne $info.previousKind) {
                    throw 'USER_PATH_OWNERSHIP_AMBIGUOUS'
                }
                $remaining = @($entries | Where-Object { $_ -cne $info.entry })
                if ($environment.GetValue('Path',$null,$option) -cne $raw) { throw 'USER_PATH_CHANGED' }
                if (!$info.existed -and !$remaining.Count) { $environment.DeleteValue('Path',$false) }
                else { $environment.SetValue('Path',($remaining -join ';'),$kind) }
                $receipt.DeleteValue($receiptId,$false)
                "USER_PATH_UNREGISTERED $Bin"
            }
        } finally { $receipt.Dispose(); $environment.Dispose() }
    } finally {
        if ($locked) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
    # The registry write is authoritative. Shells with an old environment must be restarted.
    'Open a new sign-in session if your terminal still inherits the old PATH.'
}
