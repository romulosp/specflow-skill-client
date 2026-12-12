# Windows PowerShell 5.1
Set-StrictMode -Version Latest
if ($env:SPECFLOW_SHELL -ceq 'bash') { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) }
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'SpecFlow.Release.ps1')
. (Join-Path $PSScriptRoot 'SpecFlow.Project.ps1')
. (Join-Path $PSScriptRoot 'SpecFlow.Profile.ps1')
. (Join-Path $PSScriptRoot 'SpecFlow.Recovery.ps1')
. (Join-Path $PSScriptRoot 'SpecFlow.Method.ps1')

try {
    $verb = if ($args.Count) { [string]$args[0] } else { '' }
    $script:SpecFlowCommand = $verb
    $target = if ($args.Count -gt 1) { [string]$args[1] } else { '' }
    $root = (Get-Location).ProviderPath
    $distribution = Split-Path $PSScriptRoot -Parent
    if ($verb -ceq 'skills') {
        if ($args.Count -ne 1) { throw [ArgumentException]::new('INVALID_ARGUMENTS') }
        Show-MethodCatalog
        exit 0
    }
    $methodNames = foreach ($entry in (Get-MethodCatalog)) { $entry.name; $entry.aliases }
    if ($verb -ceq '--compat-cli' -or $verb -cin $methodNames -or $verb -cmatch '^--(project|json)(=|$)') {
        Invoke-SpecFlowMethod $distribution $root $args
        exit $LASTEXITCODE
    }
    if ($args.Count -gt 2 -or ($target -and $verb -cnotin @('init','activate'))) {
        throw [ArgumentException]::new('INVALID_ARGUMENTS')
    }
    switch -CaseSensitive ($verb) {
        '--help' {
            @'
SpecFlow Skill Launcher
=======================

PROJETO
  specflow init                    Instala Codex e Copilot no diretório atual
  specflow init codex|copilot|all    Escolhe as integrações para instalar
  specflow update                  Atualiza o projeto com a release ativa
  specflow doctor                  Diagnostica o projeto e o launcher
  specflow recover                 Recupera uma instalação interrompida

COMECE UMA CHANGE
  specflow nova-change "Melhorar o login"
  specflow contexto --agent codex
  specflow contexto --json         Consulta a revisão e o checkpoint

CATÁLOGO
  specflow skills                  Lista fases, aliases e operações técnicas

COMPATIBILIDADE
  specflow --compat-cli --help     Mostra os comandos da CLI original

LAUNCHER
  specflow --version               Mostra a release ativa
  specflow --help                  Mostra esta ajuda
  specflow activate <versão>        Ativa uma release local
  specflow register                Adiciona o launcher ao PATH do usuário
  specflow unregister              Remove a entrada registrada pelo launcher

Códigos: 0 sucesso, 1 conflito ou impedimento, 2 entrada inválida.
'@
            ''
            Show-MethodCatalog
        }
        'register' { [void](Read-Release $distribution); Set-LauncherRegistration $PSScriptRoot $true }
        'unregister' { Set-LauncherRegistration $PSScriptRoot $false }
        'recover' { Restore-ProjectTransaction $root }
        'activate' { Set-ActiveRelease $distribution $target }
        default {
            if ($verb -and $verb -cnotin @('--version','init','update','doctor')) {
                throw [ArgumentException]::new('INVALID_COMMAND')
            }
            if ($verb -ceq 'init' -and $args.Count -eq 1) { $target = 'all' }
            if ($verb -ceq 'init' -and $target -cnotin @('codex','copilot','all')) {
                throw [ArgumentException]::new('INVALID_CLIENT')
            }
            $release = Read-Release $distribution
            if (!$verb -or $verb -ceq '--version') {
                "SpecFlow Skill $($release.Version)"
                if (!$verb) {
                    ''
                    '  specflow init     Instala Codex e Copilot no projeto atual'
                    '  specflow skills   Lista os comandos da metodologia'
                    '  specflow --help   Mostra a ajuda completa'
                }
                exit 0
            }
            if ($verb -ceq 'doctor') {
                "ACTIVE_VERSION $($release.Version)"
                $pathHealthy = Show-LauncherStatus $PSScriptRoot
                $healthy = Show-ProjectStatus $root $release
                if (!$pathHealthy -or !$healthy) { exit 1 }
            } else {
                Install-Project $root $release $verb $target
            }
        }
    }
    exit 0
} catch [ArgumentException] {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
