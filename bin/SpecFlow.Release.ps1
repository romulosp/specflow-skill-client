$script:Utf8 = [Text.UTF8Encoding]::new($false, $true)
$script:Clients = @{ codex = '.agents/skills'; copilot = '.github/skills' }
$script:Limit = 16MB

function Get-Digest([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function ConvertTo-Bytes($Value) {
    ,($script:Utf8.GetBytes(($Value | ConvertTo-Json -Depth 35 -Compress) + [char]10))
}

function ConvertFrom-Bytes([byte[]]$Bytes) {
    $script:Utf8.GetString($Bytes).TrimStart([char]0xfeff) | ConvertFrom-Json -ErrorAction Stop
}

function Assert-RelativePath([string]$Ref) {
    foreach ($part in $Ref.Split('/')) {
        if ($part -notmatch '^[a-zA-Z0-9_.-]+$' -or $part.EndsWith('.') -or
            $part -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|$)') {
            throw "UNSAFE_PATH $Ref"
        }
    }
}

function Assert-LocalDirectory([string]$Root) {
    if ($Root -notmatch '^[A-Za-z]:\\') { throw 'UNSUPPORTED_FILESYSTEM_ROOT' }
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Root))
    if ($drive.DriveType -ne 'Fixed' -or $drive.DriveFormat -ne 'NTFS') {
        throw 'UNSUPPORTED_FILESYSTEM'
    }
    $dir = [IO.DirectoryInfo]::new($Root)
    while ($null -ne $dir) {
        if (!$dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'UNSAFE_ROOT'
        }
        $dir = $dir.Parent
    }
}

function Get-ContainedPath([string]$Root, [string]$Ref) {
    Assert-RelativePath $Ref
    $cursor = $Root
    foreach ($piece in $Ref.Split('/')) {
        if ([IO.File]::Exists($cursor)) { throw "PARENT_CONFLICT $Ref" }
        if ([IO.Directory]::Exists($cursor)) {
            foreach ($entry in [IO.Directory]::EnumerateFileSystemEntries($cursor)) {
                $actual = [IO.Path]::GetFileName($entry)
                if ($actual -ieq $piece -and $actual -cne $piece) { throw "CASE_CONFLICT $Ref" }
            }
        }
        $cursor = [IO.Path]::Combine($cursor, $piece)
        try { $attributes = [IO.File]::GetAttributes($cursor) }
        catch [IO.FileNotFoundException] { continue }
        catch [IO.DirectoryNotFoundException] { continue }
        if ($attributes -band [IO.FileAttributes]::ReparsePoint) { throw "REPARSE_POINT $Ref" }
    }
    $cursor
}

function Read-LocalBytes([string]$Path, [long]$Limit = $script:Limit) {
    $stream = [IO.File]::Open($Path, 'Open', 'Read', 'Read')
    try {
        if ($stream.Length -gt $Limit) { throw 'FILE_TOO_LARGE' }
        $buffer = [IO.MemoryStream]::new()
        try { $stream.CopyTo($buffer); ,($buffer.ToArray()) }
        finally { $buffer.Dispose() }
    } finally { $stream.Dispose() }
}

function Read-Package([byte[]]$ArchiveBytes, [string]$Client, [string]$Version) {
    Add-Type -AssemblyName System.IO.Compression
    $stream = [IO.MemoryStream]::new($ArchiveBytes, $false)
    try {
        $zip = [IO.Compression.ZipArchive]::new($stream, 'Read')
        try {
            if ($zip.Entries.Count -gt 512) { throw 'ZIP_ENTRY_LIMIT' }
            $files = @{}
            $total = 0L
            foreach ($entry in $zip.Entries) {
                $ref = $entry.FullName
                Assert-RelativePath $ref
                if ($files.ContainsKey($ref) -or (($entry.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000 -or
                    ($entry.ExternalAttributes -band 0x410)) { throw "INVALID_ZIP_ENTRY $ref" }
                $total += $entry.Length
                if ($total -gt $script:Limit) { throw 'ZIP_SIZE_LIMIT' }
                $inputStream = $entry.Open()
                $buffer = [IO.MemoryStream]::new()
                try {
                    $chunk = [byte[]]::new(8192)
                    while (($count = $inputStream.Read($chunk, 0, $chunk.Length)) -gt 0) {
                        if ($buffer.Length + $count -gt $entry.Length) { throw 'ZIP_EXPANSION_LIMIT' }
                        $buffer.Write($chunk, 0, $count)
                    }
                    if ($buffer.Length -ne $entry.Length) { throw 'ZIP_LENGTH_MISMATCH' }
                    $files.Add($ref, $buffer.ToArray())
                } finally { $buffer.Dispose(); $inputStream.Dispose() }
            }
        } finally { $zip.Dispose() }
    } finally { $stream.Dispose() }

    $manifestRef = 'specflow-skill-manifest.json'
    if (!$files.ContainsKey($manifestRef)) { throw 'PACKAGE_MANIFEST_MISSING' }
    $manifest = ConvertFrom-Bytes $files[$manifestRef]
    $files.Remove($manifestRef)
    $entries = @($manifest.files.PSObject.Properties)
    if ($manifest.schemaVersion -ne 1 -or $manifest.product -cne 'specflow-skill' -or
        $manifest.version -cne $Version -or $manifest.client -cne $Client -or
        $manifest.skillsDestination -cne $script:Clients[$Client] -or $entries.Count -ne $files.Count) {
        throw "PACKAGE_MANIFEST_MISMATCH $Client"
    }
    $skillCount = 0
    foreach ($entry in $entries) {
        $ref = $entry.Name
        if (!$files.ContainsKey($ref) -or $ref -cnotin $files.Keys -or
            $entry.Value -cne (Get-Digest $files[$ref])) { throw "PACKAGE_FILE_MISMATCH $ref" }
        if ($ref -cmatch '^skills/[a-z0-9-]+/SKILL\.md$') {
            if ($script:Utf8.GetString($files[$ref]) -cnotmatch '(?s)^---\r?\nname: [a-z0-9-]+\r?\n.+?\r?\n---') {
                throw "INVALID_SKILL $ref"
            }
            $skillCount++
        } elseif ($ref.StartsWith('skills/')) { throw "INVALID_SKILL_PATH $ref" }
    }
    if (!$skillCount) { throw 'SKILLS_MISSING' }
    $files
}

function Read-Release([string]$Distribution, [string]$Version, [string]$ExpectedDigest) {
    Assert-LocalDirectory $Distribution
    if (!$Version) {
        $active = ConvertFrom-Bytes (Read-LocalBytes (Get-ContainedPath $Distribution 'release/active.json') 32768)
        if ($active.schemaVersion -ne 1) { throw 'ACTIVE_SCHEMA_UNSUPPORTED' }
        $Version = $active.version
        $ExpectedDigest = $active.manifestSha256
        if ($ExpectedDigest -cnotmatch '^[a-f0-9]{64}$') { throw 'ACTIVE_DIGEST_INVALID' }
    }
    if ($Version -cnotmatch '^\d{1,5}\.\d{1,5}\.\d{1,5}$') { throw [ArgumentException]::new('INVALID_VERSION') }
    $prefix = "release/$Version"
    $raw = Read-LocalBytes (Get-ContainedPath $Distribution "$prefix/release-manifest.json") 65536
    $hash = Get-Digest $raw
    if ($ExpectedDigest -and $hash -cne $ExpectedDigest) { throw 'RELEASE_DIGEST_MISMATCH' }
    $manifest = ConvertFrom-Bytes $raw
    if ($manifest.schemaVersion -ne 1 -or $manifest.product -cne 'specflow-skill' -or
        $manifest.version -cne $Version -or $manifest.memorySchema -ne 1) { throw 'RELEASE_INCOMPATIBLE' }
    $sums = $script:Utf8.GetString((Read-LocalBytes (Get-ContainedPath $Distribution "$prefix/SHA256SUMS") 65536))
    $packages = @{}
    foreach ($client in @('codex','copilot')) {
        $name = "specflow-skill-$Version-$client.zip"
        $expected = $manifest.packages.$client
        if ($expected -cnotmatch '^[a-f0-9]{64}$' -or
            @($sums -split '\r?\n' | Where-Object { $_ -cmatch ('^[a-f0-9]{64}  ' + [regex]::Escape($name) + '$') }).Count -ne 1 -or
            ($sums -split '\r?\n') -cnotcontains "$expected  $name") { throw "CHECKSUM_MISSING $name" }
        $bytes = Read-LocalBytes (Get-ContainedPath $Distribution "$prefix/$name")
        if ((Get-Digest $bytes) -cne $expected) { throw "PACKAGE_DIGEST_MISMATCH $name" }
        $packages[$client] = Read-Package $bytes $client $Version
        if ($script:SpecFlowCommand -ceq 'doctor') { Write-Host "PACKAGE_OK $name $expected" }
    }
    [pscustomobject]@{ Version = $Version; ManifestSha256 = $hash; Packages = $packages; MemorySchema = $manifest.memorySchema }
}

function Set-ActiveRelease([string]$Distribution, [string]$Version) {
    if (!$Version) { throw [ArgumentException]::new('VERSION_REQUIRED') }
    $candidate = Read-Release $Distribution $Version
    $path = Get-ContainedPath $Distribution 'release/active.json'
    $temporary = Get-ContainedPath $Distribution ("release/active-" + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllBytes($temporary, (ConvertTo-Bytes @{ schemaVersion = 1; version = $candidate.Version; manifestSha256 = $candidate.ManifestSha256 }))
        $path = Get-ContainedPath $Distribution 'release/active.json'
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temporary, $path, [NullString]::Value) }
        else { [IO.File]::Move($temporary, $path) }
    } finally {
        if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
    }
    "ACTIVE_VERSION $Version"
}
