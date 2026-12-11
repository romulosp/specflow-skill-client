function Get-MethodCatalog {
    ConvertFrom-Bytes (Read-LocalBytes (Join-Path $PSScriptRoot 'specflow-commands.json') 65536)
}

function Show-MethodCatalog {
    'SpecFlow | Comandos da metodologia'
    ''
    'FASES INTERATIVAS'
    foreach ($entry in (Get-MethodCatalog)) {
        if ($entry.kind -cne 'agent') { continue }
        $name = $entry.name
        if ($entry.aliases.Count) { $name += " (alias: $($entry.aliases -join ', '))" }
        '  {0,-43} {1}' -f $name, $entry.skill
    }
    ''
    '  Opções das fases: --agent codex|copilot, --prepare-only'
    ''
    'OPERAÇÕES LOCAIS'
    foreach ($entry in (Get-MethodCatalog)) {
        if ($entry.kind -cne 'local') { continue }
        $usage = if ($entry.PSObject.Properties['positional']) { "<$($entry.positional)>" }
        elseif ($entry.PSObject.Properties['required']) {
            ($entry.required | ForEach-Object { "--$_ <$_>" }) -join ' '
        }
        if ($entry.PSObject.Properties['flags']) {
            $usage = (@($usage) + @($entry.flags | ForEach-Object { "[--$_]" })) -join ' '
        }
        '  {0,-23} {1}' -f $entry.name, $usage
    }
    ''
    '  Opções comuns: --project <pasta>, --change <id>, --json'
}

function Invoke-SpecFlowMethod([string]$Distribution, [string]$Root, [string[]]$Arguments) {
    $release = Read-Release $Distribution
    $files = $release.Packages['codex']
    $module = 'validators/specflow_core/terminal.py'
    if (!$files.ContainsKey($module)) { throw 'METHOD_RUNTIME_UNAVAILABLE Activate a release with terminal support.' }
    $compatible = $Arguments.Count -gt 0 -and $Arguments[0] -ceq '--compat-cli'
    if ($compatible -and !$files.ContainsKey('validators/specflow_core/compat_cli.py')) {
        throw 'COMPAT_CLI_UNAVAILABLE Activate a release with CLI compatibility.'
    }
    $scratch = [IO.Path]::Combine([IO.Path]::GetTempPath(), ('specflow-method-' + [guid]::NewGuid().ToString('N')))
    [void][IO.Directory]::CreateDirectory($scratch)
    $written = [Collections.Generic.List[string]]::new()
    try {
        foreach ($ref in $files.Keys) {
            if (!$compatible -and $ref -cnotmatch '^validators/specflow_core(/[a-zA-Z0-9_.-]+)+$') { continue }
            $path = Get-ContainedPath $scratch $ref
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
            $written.Add($path)
            [IO.File]::WriteAllBytes($path, $files[$ref])
        }
        $inputPath = Join-Path $scratch 'request.json'
        $catalogPath = Join-Path $PSScriptRoot 'specflow-commands.json'
        $excluded = [Collections.Generic.List[string]]::new()
        $excluded.Add($Root.TrimEnd('\') + '\')
        $ancestor = [IO.DirectoryInfo]::new($Root)
        while ($ancestor) {
            if ([IO.File]::Exists((Join-Path $ancestor.FullName '.specflow/project.json'))) {
                $excluded.Add($ancestor.FullName.TrimEnd('\') + '\')
                break
            }
            $ancestor = $ancestor.Parent
        }
        for ($i=0; $i -lt $Arguments.Count; $i++) {
            $item = $Arguments[$i]
            if ($item -ceq '--') { break }
            $project = if ($item.StartsWith('--project=')) { $item.Substring(10) }
                       elseif ($item -ceq '--project' -and $i+1 -lt $Arguments.Count) { $Arguments[$i+1] }
            if ($project) {
                $absolute = [IO.Path]::GetFullPath([IO.Path]::Combine($Root,$project))
                $excluded.Add($absolute.TrimEnd('\') + '\')
            }
        }
        # Compatibility init also accepts an absolute positional destination.
        if ($compatible -and $Arguments -ccontains 'init') {
            foreach ($argument in $Arguments) {
                if (![IO.Path]::IsPathRooted($argument)) { continue }
                $destination = if ($argument -match '^[/\\][^/\\]') {
                    [IO.Path]::Combine([IO.Path]::GetPathRoot($Root), $argument.TrimStart('/','\'))
                } else { $argument }
                $destination = [IO.Path]::GetFullPath($destination)
                $excluded.Add($destination.TrimEnd('\') + '\')
            }
        }
        $command = @(
            Get-Command python.exe -CommandType Application -All -ErrorAction SilentlyContinue |
                Where-Object {
                    $source = $_.Source
                    [IO.Path]::IsPathRooted($source) -and !@($excluded | Where-Object {
                        $source.StartsWith($_, [StringComparison]::OrdinalIgnoreCase)
                    }).Count
                }
        ) | Select-Object -First 1
        if (!$command) { throw 'PYTHON_UNAVAILABLE Install or enable an authorized Python 3.11+.' }
        $written.Add($inputPath)
        [IO.File]::WriteAllBytes($inputPath, (ConvertTo-Bytes @{ cwd=$Root; arguments=$Arguments }))
        $catalogCopy = Join-Path $scratch 'catalog.json'
        $written.Add($catalogCopy)
        [IO.File]::WriteAllBytes($catalogCopy, (Read-LocalBytes $catalogPath 65536))
        $loader = "import sys; sys.path.insert(0,sys.argv[1]); from validators.specflow_core.terminal import main; sys.exit(main(sys.argv[1]))"
        & $command.Source -I -B -X utf8 -c $loader $scratch
    } finally {
        foreach ($path in $written) { [IO.File]::Delete($path) }
        $directories = @(
            $written | ForEach-Object {
                $dir = [IO.Path]::GetDirectoryName($_)
                while ($dir -and $dir -cne $scratch) {
                    $dir
                    $dir = [IO.Path]::GetDirectoryName($dir)
                }
            } | Sort-Object -Unique | Sort-Object Length -Descending
        )
        foreach ($dir in $directories) {
            if ([IO.Directory]::Exists($dir)) { [IO.Directory]::Delete($dir) }
        }
        [IO.Directory]::Delete($scratch)
    }
}
