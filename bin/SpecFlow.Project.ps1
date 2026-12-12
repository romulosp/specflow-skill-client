$script:Inventory = '.specflow/managed-files.json'
$script:Project = '.specflow/project.json'
$script:Policy = '.specflow/policies/policy-v1.json'
$script:Lock = '.specflow/write.lock'
$script:Journal = '.specflow/launcher-journal'
$script:Guides = @('AGENTS.md','specs/changes/README.md','specs/knowledge/README.md')
$script:Configuration = 'configuracao.properties'

function Test-OwnedRef([string]$Ref) {
    $Ref -cin @($script:Project,$script:Policy) -or
        $Ref -cmatch '^specs/templates/(proposal|spec|design|tasks|memory|validation)-template\.md$' -or
        $Ref -cmatch '^(\.agents|\.github)/skills/[a-z0-9-]+/SKILL\.md$' -or
        $Ref -cmatch '^\.specflow/runtime/(LICENSE|docs/(instalacao|instalacao-launcher|protocolo)\.md|skills/[a-z0-9-]+/SKILL\.md|templates/(changes/[a-z]+\.md|project/(AGENTS\.md|specs/(changes|knowledge)/README\.md))|validators/specflow_core(/[a-zA-Z0-9_.-]+)+)$'
}

function Test-LegacyRef([string]$Ref) {
    $Ref -ceq '.agents/SPECFLOW.md' -or
        $Ref -cmatch '^docs/(adr|comandos|modelagem|security-audit)/' -or
        $Ref -cmatch '^specs/shared/(process|testing)/' -or
        $Ref -cmatch '^specs/(changes|knowledge)/README\.md$'
}

function Get-ExistingDigest([string]$Root, [string]$Ref) {
    $path = Get-ContainedPath $Root $Ref
    if ([IO.Directory]::Exists($path)) { throw "DIRECTORY_CONFLICT $Ref" }
    if ([IO.File]::Exists($path)) { Get-Digest (Read-LocalBytes $path) }
}

function Read-Inventory([string]$Root, $Release) {
    $path = Get-ContainedPath $Root $script:Inventory
    if (![IO.File]::Exists($path)) { return }
    $raw = Read-LocalBytes $path
    $record = ConvertFrom-Bytes $raw
    if ($record.schemaVersion -ne 1 -or $record.version -cnotmatch '^\d{1,5}\.\d{1,5}\.\d{1,5}$') {
        throw 'INVENTORY_INCOMPATIBLE'
    }
    $distribution = $record.PSObject.Properties['distribution']
    $legacy = $null -eq $distribution
    if ($legacy) {
        $supported = $record.version -cin @('0.2.1','0.2.2','0.2.3','0.2.4','0.3.0')
    } else {
        $supported = $distribution.Value -ceq 'specflow-skill' -and ($record.version -ceq '0.2.0' -or
            ([version]$record.version -ge [version]'0.3.0' -and [version]$record.version -le [version]$Release.Version))
    }
    if (!$supported) {
        throw 'INVENTORY_INCOMPATIBLE'
    }
    foreach ($client in $record.integrations) {
        if ($client -cnotin @('codex','copilot')) { throw 'INVENTORY_CLIENT_INVALID' }
    }
    $files = @{}
    $retired = @{}
    foreach ($entry in $record.files.PSObject.Properties) {
        if ($entry.Value -cnotmatch '^[a-f0-9]{64}$') {
            throw "INVENTORY_OWNERSHIP_INVALID $($entry.Name)"
        }
        if (Test-OwnedRef $entry.Name) {
            $files.Add($entry.Name, [string]$entry.Value)
        } elseif (($legacy -or $record.version -ceq '0.5.3') -and (Test-LegacyRef $entry.Name)) {
            Assert-RelativePath $entry.Name
            $retired.Add($entry.Name, [string]$entry.Value)
        } else {
            throw "INVENTORY_OWNERSHIP_INVALID $($entry.Name)"
        }
    }
    if (!$files.ContainsKey($script:Project) -or !$files.ContainsKey($script:Policy)) {
        throw 'INVENTORY_REQUIRED_FILES_MISSING'
    }
    [pscustomobject]@{ Version=$record.version; Clients=@($record.integrations | Sort-Object -Unique); Files=$files;
        Retired=$retired; Legacy=$legacy; Digest=(Get-Digest $raw) }
}

function Get-TemplateBytes($Files, [string]$Ref) {
    if (!$Files.ContainsKey($Ref)) { throw "RELEASE_REQUIRED_FILE_MISSING $Ref" }
    ,($Files[$Ref])
}

function New-ProjectPlan([string]$Root, $Release, $Previous, [string[]]$Clients) {
    $plan = [ordered]@{}
    foreach ($client in $Clients) {
        $payload = $Release.Packages[$client]
        foreach ($ref in ($payload.Keys | Sort-Object)) {
            $runtime = ".specflow/runtime/$ref"
            if (!(Test-OwnedRef $runtime)) { throw "RUNTIME_DESTINATION_INVALID $ref" }
            if ($plan.Contains($runtime) -and (Get-Digest $plan[$runtime]) -ne (Get-Digest $payload[$ref])) {
                throw "SHARED_FILE_CONFLICT $ref"
            }
            $plan[$runtime] = $payload[$ref]
            if ($ref.StartsWith('skills/')) { $plan[($script:Clients[$client] + '/' + $ref.Substring(7))] = $payload[$ref] }
        }
    }
    $bootstrap = $Release.Packages['codex']
    if ($Clients.Count) { $bootstrap = $Release.Packages[$Clients[0]] }
    foreach ($guide in $script:Guides) {
        if (!(Get-ExistingDigest $Root $guide)) { $plan[$guide] = Get-TemplateBytes $bootstrap "templates/project/$guide" }
    }
    foreach ($template in @('proposal','spec','design','tasks','memory','validation')) {
        $plan["specs/templates/$template-template.md"] = Get-TemplateBytes $bootstrap "templates/changes/$template.md"
    }
    $plan[$script:Policy] = Get-TemplateBytes $bootstrap 'validators/specflow_core/assets/policy-v1.json'
    $policy = ConvertFrom-Bytes $plan[$script:Policy]
    if ($null -eq $Previous) {
        if (Get-ExistingDigest $Root $script:Project) { throw 'PROJECT_WITHOUT_OWNERSHIP' }
        $name = [IO.Path]::GetFileName($Root.TrimEnd('\')) -creplace '[^A-Za-z0-9_-]', '-'
        $name = $name.Substring(0,[Math]::Min($name.Length,80)).Trim('-','_')
        if (!$name) { $name = 'project' }
        $plan[$script:Project] = ConvertTo-Bytes @{
            schemaVersion=1; projectId=$name; policyId=$policy.policyId; policyVersion=$policy.policyVersion
            policyDigest=(Get-Digest $plan[$script:Policy]); changesPath='specs/changes'; knowledgePath='specs/knowledge'
        }
    } else {
        $plan[$script:Project] = Read-LocalBytes (Get-ContainedPath $Root $script:Project)
        $project = ConvertFrom-Bytes $plan[$script:Project]
        if ($project.schemaVersion -ne 1 -or $project.policyId -cne $policy.policyId -or
            $project.policyVersion -cne $policy.policyVersion -or $project.policyDigest -cne (Get-Digest $plan[$script:Policy]) -or
            $project.changesPath -cne 'specs/changes' -or $project.knowledgePath -cne 'specs/knowledge') {
            throw 'PROJECT_POLICY_INCOMPATIBLE'
        }
    }
    if (!(Get-ExistingDigest $Root $script:Configuration)) {
        $plan[$script:Configuration] = Get-TemplateBytes $bootstrap 'validators/specflow_core/assets/configuracao.example.properties'
    }
    $ignore = Get-ContainedPath $Root '.gitignore'
    $old = ''
    if ([IO.File]::Exists($ignore)) { $old = $script:Utf8.GetString((Read-LocalBytes $ignore)) }
    $lines = $old -split '\r?\n'
    $last = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -cin @('/configuracao.properties','configuracao.properties')) { $last = $i }
    }
    if ($last -ge 0) {
        for ($i = $last + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i].TrimStart().StartsWith('!')) { throw 'IGNORE_PROTECTION_CONFLICT' }
        }
    } else {
        $lf = [string][char]10
        if ($old.Contains(([string][char]13 + $lf))) { $lf = [string][char]13 + $lf }
        if ($old -and !$old.EndsWith([string][char]10)) { $old += $lf }
        $plan['.gitignore'] = $script:Utf8.GetBytes($old + '/configuracao.properties' + $lf)
    }
    $plan
}

function Add-ProjectDirectories([string]$Root, [string]$Ref) {
    $parts = $Ref.Split('/')
    for ($i=1; $i -lt $parts.Count; $i++) {
        $path = Get-ContainedPath $Root ($parts[0..($i-1)] -join '/')
        if (![IO.Directory]::Exists($path)) { [void][IO.Directory]::CreateDirectory($path) }
    }
}

function Assert-SingleLink([string]$Path) {
    $links = @(& "$env:SystemRoot\System32\fsutil.exe" hardlink list $Path)
    if ($LASTEXITCODE -ne 0 -or $links.Count -ne 1) { throw 'HARDLINK_OR_LINK_COUNT_UNAVAILABLE' }
}
function Get-LockToken([string]$Root) {
    Assert-LocalDirectory $Root
    Add-ProjectDirectories $Root $script:Lock
    $path = Get-ContainedPath $Root $script:Lock
    $token = [guid]::NewGuid().ToString('N')
    try { $stream = [IO.File]::Open($path,'CreateNew','Write','Read') }
    catch [IO.IOException] { throw 'PROJECT_BUSY_OR_LOCK_IO_ERROR' }
    try {
        $bytes = [Text.Encoding]::ASCII.GetBytes($token)
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
    } catch {
        $stream.Dispose()
        throw
    }
    $stream.Dispose()
    $lease = [IO.File]::Open($path,'Open','Read','Read')
    try {
        if ([IO.File]::ReadAllText($path) -cne $token) { throw 'LOCK_OWNERSHIP_CHANGED' }
    } catch { $lease.Dispose(); throw }
    [pscustomobject]@{ Token=$token; Stream=$lease }
}

function Remove-ProjectLock([string]$Root, [string]$Token) {
    $path = Get-ContainedPath $Root $script:Lock
    if ([IO.File]::ReadAllText($path) -cne $Token) { throw 'LOCK_OWNERSHIP_CHANGED' }
    [IO.File]::Delete($path)
}

function Remove-Stage([string]$Root, [string[]]$Refs) {
    foreach ($ref in $Refs) {
        $path = Get-ContainedPath $Root $ref
        if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
    }
    [IO.Directory]::Delete((Get-ContainedPath $Root $script:Journal))
}

function Invoke-ProjectWrites([string]$Root, $Plan, $Before, $After, [string]$Token) {
    if (!$Plan.Count) { return }
    $staged = [Collections.Generic.List[string]]::new()
    $written = [Collections.Generic.List[object]]::new()
    $created = [Collections.Generic.List[string]]::new()
    $journalRef = "$script:Journal/journal.json"
    $preserve = $false
    $journal = Get-ContainedPath $Root $script:Journal
    if ([IO.Directory]::Exists($journal) -or [IO.File]::Exists($journal)) { throw 'RECOVERY_REQUIRED' }
    [void][IO.Directory]::CreateDirectory($journal)
    try {
        $entries = @()
        $index = 0
        foreach ($ref in $Plan.Keys) {
            $new = "$script:Journal/new-$index.bin"
            $backup = "$script:Journal/old-$index.bin"
            $staged.Add($new)
            $staged.Add($backup)
            $staging = [IO.File]::Open((Get-ContainedPath $Root $new),'CreateNew','Write','None')
            try {
                $bytes = $Plan[$ref]
                $staging.Write($bytes,0,$bytes.Length)
                $staging.Flush($true)
            } finally { $staging.Dispose() }
            $pieces = $ref.Split('/')
            for ($i=1; $i -lt $pieces.Count; $i++) {
                $parent = $pieces[0..($i-1)] -join '/'
                if (![IO.Directory]::Exists((Get-ContainedPath $Root $parent)) -and !$created.Contains($parent)) {
                    $created.Add($parent)
                }
            }
            $entries += [pscustomobject]@{ ref=$ref; before=$Before[$ref]; after=$After[$ref]; staged=$new; backup=$backup }
            $index++
        }
        $staged.Add($journalRef)
        $journalBytes = ConvertTo-Bytes @{schemaVersion=1; lockToken=$Token; entries=$entries; directories=@($created.ToArray())}
        $stream = [IO.File]::Open((Get-ContainedPath $Root $journalRef),'CreateNew','Write','None')
        try { $stream.Write($journalBytes,0,$journalBytes.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
        foreach ($entry in $entries) {
            Add-ProjectDirectories $Root $entry.ref
            if ([IO.File]::ReadAllText((Get-ContainedPath $Root $script:Lock)) -cne $Token -or
                (Get-ExistingDigest $Root $entry.ref) -cne $entry.before) { throw "CONCURRENT_CHANGE $($entry.ref)" }
            $destination = Get-ContainedPath $Root $entry.ref
            $source = Get-ContainedPath $Root $entry.staged
            if ($entry.before) {
                Assert-SingleLink $destination
                [IO.File]::Replace($source,$destination,(Get-ContainedPath $Root $entry.backup))
            }
            else { [IO.File]::Move($source,$destination) }
            $written.Add($entry)
            if ((Get-ExistingDigest $Root $entry.ref) -cne $entry.after) { throw "WRITE_VERIFY_FAILED $($entry.ref)" }
        }
    } catch {
        try {
            for ($index=$written.Count-1; $index -ge 0; $index--) {
                $entry = $written[$index]
                if ((Get-ExistingDigest $Root $entry.ref) -cne $entry.after) { throw "ROLLBACK_CONFLICT $($entry.ref)" }
                $destination = Get-ContainedPath $Root $entry.ref
                if ($entry.before) {
                    if ((Get-ExistingDigest $Root $entry.backup) -cne $entry.before) { throw 'BACKUP_MISMATCH' }
                    [IO.File]::Replace((Get-ContainedPath $Root $entry.backup),$destination,[NullString]::Value)
                } else { [IO.File]::Delete($destination) }
            }
            for ($index=$created.Count-1; $index -ge 0; $index--) {
                $dir = Get-ContainedPath $Root $created[$index]
                if ([IO.Directory]::Exists($dir) -and ![IO.Directory]::EnumerateFileSystemEntries($dir).GetEnumerator().MoveNext()) {
                    [IO.Directory]::Delete($dir)
                }
            }
        } catch {
            $preserve = $true
            throw "RECOVERY_REQUIRED $($_.Exception.Message)"
        }
        throw
    } finally {
        if (!$preserve) { Remove-Stage $Root $staged.ToArray() }
    }
}

function Install-Project([string]$Root,$Release,[string]$Verb,[string]$Target) {
    Assert-LocalDirectory $Root
    $control = Get-ContainedPath $Root '.specflow'
    $controlExisted = [IO.Directory]::Exists($control)
    $lease = Get-LockToken $Root
    $token = $lease.Token
    $completed = $false
    try {
        if ([IO.Directory]::Exists((Get-ContainedPath $Root $script:Journal))) { throw 'RECOVERY_REQUIRED' }
        $previous = Read-Inventory $Root $Release
        if ($null -eq $previous -and $Verb -ceq 'update') { throw 'PROJECT_NOT_INSTALLED' }
        $clients = @()
        if ($null -ne $previous) {
            if ($Verb -ceq 'init' -and $previous.Version -cne $Release.Version) { throw 'USE_UPDATE_FIRST' }
            $clients += $previous.Clients
        }
        if ($Verb -ceq 'init') {
            if ($Target -ceq 'all') { $clients += 'codex','copilot' } else { $clients += $Target }
        }
        $clients = @($clients | Sort-Object -Unique)
        $ignoreBefore = Get-ExistingDigest $Root '.gitignore'
        $plan = New-ProjectPlan $Root $Release $previous $clients
        $owned = [ordered]@{}
        $before = @{}
        $after = @{}
        $changes = [ordered]@{}
        if ($null -ne $previous) {
            foreach ($ref in $previous.Retired.Keys) {
                if ((Get-ExistingDigest $Root $ref) -cne $previous.Retired[$ref]) { throw "MANAGED_FILE_DIVERGED $ref" }
            }
            foreach ($ref in $previous.Files.Keys) {
                if (!$plan.Contains($ref)) { throw "MANAGED_FILE_RETIRED $ref" }
                if ((Get-ExistingDigest $Root $ref) -cne $previous.Files[$ref]) { throw "MANAGED_FILE_DIVERGED $ref" }
            }
        }
        foreach ($ref in $plan.Keys) {
            $actual = Get-ExistingDigest $Root $ref
            if ($ref -ceq '.gitignore' -and $actual -cne $ignoreBefore) { throw 'IGNORE_CHANGED' }
            $expected = Get-Digest $plan[$ref]
            if (Test-OwnedRef $ref) {
                if ($actual -and $actual -cne $expected -and ($null -eq $previous -or
                    !$previous.Files.ContainsKey($ref) -or $previous.Files[$ref] -cne $actual)) {
                    throw "UNMANAGED_FILE_CONFLICT $ref"
                }
                $owned[$ref] = $expected
            } elseif ($ref -cne '.gitignore' -and $actual -and $actual -cne $expected) {
                throw "AUTHORIAL_FILE_CONFLICT $ref"
            }
            if ($actual -cne $expected) {
                $changes[$ref] = $plan[$ref]; $before[$ref] = $actual; $after[$ref] = $expected
            }
        }
        $oldInventory = Get-ExistingDigest $Root $script:Inventory
        if ($null -ne $previous -and $oldInventory -cne $previous.Digest) { throw 'INVENTORY_CHANGED' }
        $sameInventory = $null -ne $previous -and $previous.Version -ceq $Release.Version -and
            !$previous.Legacy -and !$previous.Retired.Count -and
            ($previous.Clients -join ',') -ceq ($clients -join ',') -and $owned.Count -eq $previous.Files.Count
        if ($sameInventory) {
            foreach ($ref in $owned.Keys) {
                if ($owned[$ref] -cne $previous.Files[$ref]) { $sameInventory = $false; break }
            }
        }
        if (!$sameInventory) {
            $changes[$script:Inventory] = ConvertTo-Bytes @{
                schemaVersion=1; distribution='specflow-skill'; version=$Release.Version; integrations=$clients; files=$owned
            }
            $before[$script:Inventory] = $oldInventory
            $after[$script:Inventory] = Get-Digest $changes[$script:Inventory]
        }
        Invoke-ProjectWrites $Root $changes $before $after $token
        $completed = $true
        "PROJECT_OK $($Release.Version) clients=$($clients -join ',') changed=$($changes.Count)"
    } finally {
        $lease.Stream.Dispose()
        Remove-ProjectLock $Root $token
        if (!$completed -and !$controlExisted -and [IO.Directory]::Exists($control) -and
            ![IO.Directory]::EnumerateFileSystemEntries($control).GetEnumerator().MoveNext()) {
            [IO.Directory]::Delete($control)
        }
    }
}

function Show-ProjectStatus([string]$Root,$Release) {
    Assert-LocalDirectory $Root
    $healthy = $true
    if ([IO.Directory]::Exists((Get-ContainedPath $Root $script:Journal))) { Write-Host 'RECOVERY_REQUIRED'; $healthy=$false }
    if ([IO.File]::Exists((Get-ContainedPath $Root $script:Lock))) { Write-Host 'PROJECT_BUSY'; $healthy=$false }
    $record = Read-Inventory $Root $Release
    if ($null -eq $record) {
        Write-Host 'PROJECT_NOT_INSTALLED'
        return $false
    }
    Write-Host "PROJECT_VERSION $($record.Version)"
    if ($record.Legacy -or $record.Retired.Count) {
        Write-Host 'LEGACY_INVENTORY_UPDATE_REQUIRED'
        $healthy=$false
    }
    foreach ($ref in ($record.Files.Keys | Sort-Object)) {
        try {
            $actual = Get-ExistingDigest $Root $ref
            if (!$actual) { Write-Host "MISSING $ref"; $healthy=$false }
            elseif ($actual -cne $record.Files[$ref]) { Write-Host "MODIFIED $ref"; $healthy=$false }
        } catch { Write-Host "CONFLICT $ref"; $healthy=$false }
    }
    try {
        $plan = New-ProjectPlan $Root $Release $record $record.Clients
        foreach ($ref in $plan.Keys) {
            if (!(Test-OwnedRef $ref) -or $record.Files.ContainsKey($ref)) { continue }
            $hash = Get-ExistingDigest $Root $ref
            if ($record.Version -cne $Release.Version -and !$hash) { Write-Host "AVAILABLE_IN_UPDATE $ref"; continue }
            if (!$hash) { Write-Host "MISSING $ref"; $healthy=$false }
            elseif ($hash -cne (Get-Digest $plan[$ref])) { Write-Host "CONFLICT $ref"; $healthy=$false }
            else { Write-Host "UNTRACKED $ref"; $healthy=$false }
        }
    } catch { Write-Host "PROJECT_COMPATIBILITY $($_.Exception.Message)"; $healthy=$false }
    $eventsRef = '.specflow/runtime/validators/specflow_core/memory/events.py'
    if ($record.Clients.Count -and $record.Files.ContainsKey($eventsRef)) {
        Write-Host "MEMORY_RUNTIME_PRESENT schema=$($Release.MemorySchema) semantic-validation=agent"
        if (!(Test-ProjectMemory $Root $Release.MemorySchema)) { $healthy=$false }
    } else { Write-Host 'MEMORY_RUNTIME_UNAVAILABLE'; $healthy=$false }
    $healthy
}


function Test-ProjectMemory([string]$Root,[int]$Schema) {
    $changes = Get-ContainedPath $Root 'specs/changes'
    $present = 0
    $healthy = $true
    if (![IO.Directory]::Exists($changes)) { return $true }
    foreach ($change in [IO.Directory]::EnumerateDirectories($changes)) {
        $id = [IO.Path]::GetFileName($change)
        if ($id -cnotmatch '^[a-zA-Z0-9][a-zA-Z0-9_-]*$') { continue }
        $relative = "specs/changes/$id/memory"
        try {
            $memory = Get-ContainedPath $Root $relative
            if (![IO.Directory]::Exists($memory)) { continue }
            foreach ($folder in [IO.Directory]::EnumerateDirectories($memory)) {
                $revision = [IO.Path]::GetFileName($folder)
                if ($revision -cnotmatch '^r[1-9][0-9]*$') { continue }
                $ref = "$relative/$revision"
                $handoff = Get-ContainedPath $Root "$ref/handoff.json"
                if ([IO.File]::Exists($handoff)) {
                    $record = ConvertFrom-Bytes (Read-LocalBytes $handoff)
                    if ($record.schemaVersion -ne $Schema -or $record.checkpoint.schemaVersion -ne $Schema -or
                        $record.checkpoint.binding.changeId -cne $id -or
                        $record.checkpoint.binding.revision -cne $revision) { throw "MEMORY_HANDOFF_INCOMPATIBLE $ref" }
                }
                $events = Get-ContainedPath $Root "$ref/events"
                if (![IO.Directory]::Exists($events)) { continue }
                $previous = $null
                $sequence = 0
                foreach ($path in ([IO.Directory]::EnumerateFiles($events,'*.json') | Sort-Object)) {
                    $name = [IO.Path]::GetFileName($path)
                    if ($name -cnotmatch '^[0-9]+\.json$') { continue }
                    $sequence++
                    $raw = Read-LocalBytes (Get-ContainedPath $Root "$ref/events/$name")
                    $event = ConvertFrom-Bytes $raw
                    if ($event.schemaVersion -ne $Schema -or $event.changeId -cne $id -or
                        $event.revision -cne $revision -or $event.sequence -ne $sequence -or
                        $name -cne ('{0:D12}.json' -f $sequence) -or $event.previousEventSha256 -cne $previous -or
                        $event.eventSha256 -cnotmatch '^[a-f0-9]{64}$') { throw "MEMORY_EVENT_INCOMPATIBLE $ref/$name" }
                    $previous = Get-Digest $raw
                    $present++
                }
            }
        } catch { Write-Host "MEMORY_CONFLICT $($_.Exception.Message)"; $healthy=$false }
    }
    Write-Host "MEMORY_EVENTS_INSPECTED $present"
    $healthy
}
