# SpecFlow Skill Launcher para Windows

Use uma distribuição de origem aprovada e confira os hashes recebidos pelo canal de distribuição. SHA-256 verifica integridade dos bytes. Para a autenticidade, verifique a origem e a assinatura quando exigida pela organização.

Extraia a distribuição em diretório local estável e gravável pelo seu usuário, por exemplo `%LOCALAPPDATA%\SpecFlowSkill`. Preserve as pastas `bin` e `release`. O launcher usa Windows PowerShell 5.1 sob a política aplicada. Com script bloqueado, encaminhe o pacote e a política ao responsável pelo ambiente.

Em CMD, execute `"<raiz>\bin\specflow.cmd" register`. Abra um novo terminal a partir de uma sessão Windows com ambiente atualizado. Se ainda herdar o PATH anterior, encerre a sessão Windows e entre novamente. Confira com `where specflow` e `specflow --help`. No Git Bash para Windows, o mesmo registro disponibiliza `specflow` pelo arquivo `bin/specflow`, que chama o launcher no Windows PowerShell 5.1. Confira com `command -v specflow` e `specflow --help`. Se o Git Bash foi aberto antes do registro, abra uma nova janela.

Na raiz do projeto, execute `specflow init` para instalar Codex e Copilot, equivalente a `specflow init all`. Para instalar apenas uma integração, use `specflow init codex` ou `specflow init copilot`. O launcher trabalha offline. Os verificadores das Skills requerem Python autorizado no ambiente do agente.

## Fases e memória no terminal

Com a release 0.4.0 ou posterior ativa, use `specflow skills` para listar os comandos. Na raiz do consumidor, ou em um de seus subdiretórios, execute:

```cmd
specflow nova-change "Continuar a entrega"
specflow contexto --change 00001-continuar-a-entrega --json
specflow contexto --change 00001-continuar-a-entrega --agent codex
specflow contexto --change 00001-continuar-a-entrega --agent copilot
```

Use o ID impresso por `nova-change`. Se houver uma única Change ativa, o launcher a seleciona. Em projeto com Codex e Copilot provisionados, informe o cliente ao abrir a sessão. `--prepare-only` imprime a instrução e `--json` devolve o preflight estruturado. Para nova Change e operações de verificação, instale ou habilite Python 3.11+ autorizado no PATH. Para abrir uma sessão, disponibilize também o executável nativo autorizado `codex.exe` ou `copilot.exe` no PATH. A autenticação e as permissões seguem o cliente. No modo interativo, confirme o escopo no cliente antes de compartilhar conteúdo do projeto.

Ao trocar de cliente, use `contexto` na mesma Change. O preflight reconcilia o checkpoint e o handoff da revisão corrente. Escrever um checkpoint exige `memoria-registrar --change <id> --request <ref>` com binding e hash esperado. Veja o [protocolo](protocolo.md) e as Skills para preparar o evento.

## Compatibilidade com a CLI original

Use `specflow --compat-cli --help` para consultar a superfície compatível. Em uma distribuição extraída, a mesma interface fica disponível em `python -B -m validators.specflow_core.compat_cli --help`. O modo aceita a seleção explícita de projeto antes ou depois do comando. Por exemplo:

```cmd
specflow --compat-cli init . --integration codex
specflow --compat-cli validar --change <id> --json
```

`specflow validar --change <id> --json` prepara a fase em leitura. Na chamada compatível, o verificador emite o recibo da auditoria vigente depois de confirmar `IMPLEMENTACAO_APROVADA`, e então avalia o gate formal de `VALIDADA`. A referência emitida, quando disponível, fica em `securityGateRef`. O recibo e a avaliação permanecem independentes da transição explícita e da execução pelo agente. A recuperação de registros é uma operação nativa separada, disponível em `specflow recuperar-registro --help`.

## Atualização

Copie a pasta versionada da distribuição verificada para `release` na raiz estável. Ative-a com `specflow activate <versão>`. A versão ativa aparece em `specflow --version`. Em cada projeto, execute `specflow doctor`, `specflow update` e novamente `specflow doctor`. Resolva conflitos em arquivos personalizados antes de repetir a operação. Preserve o journal e o lock se houver interrupção e use o diagnóstico para identificar os arquivos. Depois de confirmar que o escritor anterior encerrou, execute `specflow recover` na raiz do projeto. A recuperação compara os hashes do journal antes de limpar ou reverter os efeitos.

## Desinstalação

Execute `specflow unregister` a partir do launcher que fez o registro. Ele remove a entrada de PATH que possui e preserva os projetos e as distribuições. A pasta do launcher pode ser removida após confirmar que a entrada foi removida e que a pasta contém somente os artefatos que você pretende excluir.
