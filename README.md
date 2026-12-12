# SpecFlow Skill

O SpecFlow Skill ajuda equipes a desenvolver software com agentes de IA e manter um histórico verificável de **o que foi especificado, aprovado, implementado e testado**. Cada entrega é uma **Change**. O mesmo fluxo serve para funcionalidades, correções e refatorações em projetos novos ou existentes.

A vers?o atual ? **1.0.0**. As Skills orientam a divis?o de atividades por dom?nio, recomendam subagentes para atividades aut?nomas e registram a justificativa quando a execu??o sequencial ? escolhida. A vers?o mant?m os port?es gen?ricos de fase e aceita a atualiza??o da 0.7.0.

[ZIP para Codex](release/1.0.0/specflow-skill-1.0.0-codex.zip) · [ZIP para GitHub Copilot](release/1.0.0/specflow-skill-1.0.0-copilot.zip) · [SHA256SUMS](release/1.0.0/SHA256SUMS) · [Manifesto da release](release/1.0.0/release-manifest.json)

## Como o projeto se organiza

| Componente | Responsabilidade |
| --- | --- |
| **Agent Skills** | Orientam o agente sobre a fase autorizada, os documentos a produzir e as decisões humanas a aguardar. |
| **Launcher Windows** | Instala, atualiza e diagnostica o consumidor. Também prepara uma fase ou abre o cliente escolhido. |
| **Verificadores locais** | Conferem registros, hashes, decisões, testes, cobertura, rastreabilidade e auditoria antes de aceitar uma transição. Usam Python 3.11+ e podem ser invocados pelas Skills ou pelo terminal. |
| **SpecFlow Memory Engine** | Registra eventos por revisão e reconstrói o checkpoint e o handoff para a sessão seguinte. |

Uma Change reúne **proposta, SPEC, design e tarefas**. O manifesto vincula os quatro documentos à revisão pelos seus hashes. Pareceres, decisões humanas, evidências e progresso têm registros próprios. Quando o contrato precisa mudar, uma nova revisão preserva o histórico e permite cobrar a decisão correspondente aos novos documentos.

## Instale e comece

### No Windows com o launcher

Mantenha as pastas `bin` e `release` no mesmo diretório e confira os hashes da distribuição. Na raiz da distribuição, execute `bin\specflow.cmd register`. Abra um novo terminal e, na raiz do projeto consumidor, execute:

```cmd
specflow --version
specflow init
specflow doctor
specflow nova-change "Melhorar a recuperação de senha"
specflow contexto --json
```

`specflow init` provisiona Codex e GitHub Copilot. Use `specflow init codex` ou `specflow init copilot` para escolher um cliente. Use `specflow skills` para listar os comandos. Informe o ID retornado por `nova-change` com `--change` se houver várias Changes ativas. Para abrir uma sessão, o cliente precisa estar disponível e autenticado. `--prepare-only` mostra a instrução sem abrir a sessão.

Para atualizar da 0.7.0, disponibilize a pasta versionada, execute `specflow activate 1.0.0` e rode `specflow doctor`, `specflow update` e `specflow doctor` na raiz do consumidor. O upgrade preserva a configuração, as Changes e o histórico. [Guia do launcher e do Git Bash](docs/instalacao-launcher.md)

### Por ZIP e invocação direta

Extraia um ZIP verificado. Na raiz extraída, execute os comandos abaixo, substituindo `<projeto>` pela raiz do consumidor. Para Copilot, use `--integration copilot`.

```text
python -B -m validators.specflow_core.bootstrap init --project "<projeto>" --integration codex
python -B -m validators.specflow_core.bootstrap doctor --project "<projeto>"
```

O bootstrap instala as Skills em `.agents/skills/` para Codex e em `.github/skills/` para GitHub Copilot. O runtime fica em `.specflow/runtime/`. Abra a raiz do consumidor no cliente e peça a Skill pelo nome, com o ID da Change. Por exemplo, peça `specflow-especificar` para preparar requisitos e critérios de aceite. [Instalação por arquivos](docs/instalacao.md)

## Fases e Skills

![Diagrama das fases do SpecFlow do rascunho ao arquivo](docs/images/specflow-fases.svg)

| Operação | Skill | Condição e resultado |
| --- | --- | --- |
| Inicializar ou atualizar | [`specflow-init`](skills/specflow-init/SKILL.md) | Provisiona um consumidor e preserva sua configuração e conteúdo autoral. |
| Diagnosticar | [`specflow-doctor`](skills/specflow-doctor/SKILL.md) | Inspeciona arquivos gerenciados e configuração local, indicando divergências. |
| Abrir uma Change | [`specflow-nova-change`](skills/specflow-nova-change/SKILL.md) | Reserva um ID e cria o contrato inicial e a memória em `RASCUNHO`. |
| Retomar | [`specflow-contexto`](skills/specflow-contexto/SKILL.md) | Consulta em leitura a revisão ativa, o estado observado, as evidências e as pendências. |
| Especificar | [`specflow-especificar`](skills/specflow-especificar/SKILL.md) | Redige proposta, SPEC, design e tarefas com critérios verificáveis. |
| Esclarecer | [`specflow-esclarecer`](skills/specflow-esclarecer/SKILL.md) | Resolve ambiguidades e registra decisões de escopo na revisão em preparação. |
| Revisar a SPEC | [`specflow-revisar-spec`](skills/specflow-revisar-spec/SKILL.md) | Confere contrato, manifesto e matriz. A revisão fica em `EM_REVISAO_SPEC` até a decisão humana explícita que permite `SPEC_APROVADA`. |
| Planejar | [`specflow-planejar`](skills/specflow-planejar/SKILL.md) | Usa a SPEC aprovada para mapear requisitos, componentes e testes no plano da revisão. |
| Implementar | [`specflow-implementar`](skills/specflow-implementar/SKILL.md) | Executa o plano autorizado e registra código, testes e cobertura para `IMPLEMENTADA`. |
| Entregar para teste humano | [`specflow-teste-humano`](skills/specflow-teste-humano/SKILL.md) | Conduz as fases autorizadas até `IMPLEMENTADA`, entrega build ou harness e roteiro, e aguarda o resultado da pessoa. |
| Revisar a implementação | [`specflow-revisar-implementacao`](skills/specflow-revisar-implementacao/SKILL.md) | Confere a aderência ao contrato e os testes vigentes para `IMPLEMENTACAO_APROVADA`. |
| Auditar segurança | [`security-audit`](skills/security-audit/SKILL.md) | Registra verificações e achados para o portão independente de segurança. |
| Validar | [`specflow-validar`](skills/specflow-validar/SKILL.md) | Confere rastreabilidade e evidências da revisão, inclusive o resultado da auditoria, para `VALIDADA`. |
| Aprovar | [`specflow-aprovar`](skills/specflow-aprovar/SKILL.md) | Registra o aceite humano final da entrega validada e do resultado testado, permitindo `APROVADA`. |
| Encerrar | [`specflow-encerrar`](skills/specflow-encerrar/SKILL.md) | Exige autorização própria e comprovação do arquivamento para `ARQUIVADA`. |
| Orquestrar | [`specflow`](skills/specflow/SKILL.md) | Seleciona a fase autorizada pelo estado observado e respeita os pontos de parada. |
| Chamar teste humano pelo nome histórico | [`speckflow-teste-humano`](skills/speckflow-teste-humano/SKILL.md) | Alias do fluxo composto, com a mesma parada em `IMPLEMENTADA`. |

O aceite da SPEC libera o planejamento da revisão. O parecer técnico verifica a implementação. O resultado humano descreve o que foi observado ao testar a entrega. O aceite final é uma decisão explícita sobre a entrega validada e testada. Cada um tem seu próprio registro.

## Hooks genéricos de fase

O papel de um *hook* aqui é verificar o fechamento de uma fase e condicionar a abertura da próxima. No SpecFlow, esse controle mora no **runtime e na política da Change**, com o mesmo protocolo para todos os clientes que executam os verificadores.

**O portão é acionado automaticamente pelo SpecFlow.** Em uma Change v2, o próprio runtime confere o recibo quando recebe um pedido de preparo, início de fase ou avanço sujeito à política. O launcher também fecha automaticamente as execuções que ele iniciou. Na invocação direta da Skill, o agente chama `memoria-fase finish` para registrar o fechamento. A verificação do portão continua automática na próxima operação.

Esse controle traz benefícios para o trabalho diário:

- **Evita avançar com uma fase incompleta.** Uma SPEC aprovada ainda precisa do fechamento de `revisar-spec` para liberar `planejar`. O diagnóstico indica qual recibo falta.
- **Mantém a regra ao trocar de cliente.** Codex e Copilot consultam o mesmo histórico e passam pelo mesmo verificador. Uma sessão nova consegue identificar o próximo passo pela revisão ativa e pelos recibos.
- **Impede o reaproveitamento de um recibo desatualizado.** O portão confere os hashes da revisão e do registro ativo. O histórico preserva o que foi concluído sob os vínculos anteriores.
- **Facilita a conferência da entrega.** Cada recibo aponta para o evento de fechamento e suas provas. Uma regularização identifica a autorização humana usada, separadamente da conclusão normal.

1. **Prepare e abra a execução.** O runtime identifica projeto, Change, revisão, estado e recibo exigido.
2. **Execute e registre marcos.** Vincule evidências e pendências à execução. Publique a transição aplicável antes de fechar a fase.
3. **Feche a execução.** O launcher fecha a sessão que abriu. Na chamada direta, use `memoria-fase --action finish --execution <id> --outcome returned` com os seletores de projeto, Change e fase. A conclusão verificada retorna `receiptRef`. Bloqueio, cancelamento ou retorno com resultado pendente ficam sem recibo de conclusão.
4. **Confira o avanço.** O portão valida o recibo na preparação, no início da execução, no launcher, na CLI de compatibilidade, nas promoções diretas aplicáveis e no arquivamento.

| Para abrir | Recibo de conclusão exigido pela v2 |
| --- | --- |
| `planejar` | `revisar-spec` |
| `implementar` | `planejar` |
| `revisar-implementacao` | `implementar` ou `teste-humano` |
| `validar` | `revisar-implementacao` |
| `aprovar` | `validar` |
| `encerrar` | `aprovar` |

**Exemplo.** Em uma Change v2 com SPEC aprovada, execute `specflow planejar --change <id> --json` antes de encerrar a revisão. O preparo retorna `PHASE_RECEIPT_MISSING`. Quando a execução de `revisar-spec` for fechada com a decisão humana já registrada e a transição para `SPEC_APROVADA` publicada, repita o comando. O preparo pode avançar com o recibo vigente. Ao gravar o plano, use em `planRef` a linha `Manifesto SHA-256: <contractManifestSha256>` com o valor informado pelo preflight.

O recibo fica em `evidence/phases/<revisão>/` e vincula o evento de fechamento, o manifesto e o hash dos bytes de `change.json`. Se o vínculo divergir, o portão retorna `PHASE_RECEIPT_STALE`. Se a forma for inválida, retorna `PHASE_RECEIPT_INVALID`. O histórico preserva os recibos anteriores. Quando a entrega pode ser verificada e existe autorização humana registrada, `regularizar-recibo` emite um recibo que identifica a regularização e sua fonte. [Política v2 e protocolo dos recibos](docs/protocolo.md#política-v2-e-recibos-de-fase)

Na primeira materialização de uma Change nova, `processPolicy: true` fixa v2. Changes existentes conservam sua política em novas revisões. Registros sem marcador usam v1. O piso de cobertura vem da política efetiva, com **80% por arquivo executável e no agregado** nas políticas distribuídas e **90% como meta**. Aprovação humana e bloqueio por achados de segurança abertos são invariantes.

## Memória e retomada

![Diagrama do SpecFlow Memory Engine](docs/images/specflow-memoria.svg)

A cadeia de eventos fica junto da revisão. O **checkpoint** resume os marcos vinculados ao registro atual. O **handoff** reúne referências para a próxima sessão. O **recibo de fase** comprova a conclusão necessária para abrir uma fase v2. Em um segundo cliente, execute `specflow contexto --json` na mesma Change e consulte o estado, `receipts` e as pendências antes de retomar. A consulta é de leitura. [Protocolo operacional](docs/protocolo.md)

## Código, testes e evidências

| Local | Conteúdo |
| --- | --- |
| [`skills/`](skills) | Instruções versionadas dos agentes. |
| [`validators/specflow_core/`](validators/specflow_core) | Bootstrap, políticas, memória, recibos, transições e verificadores. |
| [`templates/`](templates) | Modelos de consumidor e contrato. |
| [`specs/changes/`](specs/changes) | Contratos, decisões, histórico e evidências do desenvolvimento. |
| [`release/`](release) | Pacotes versionados e manifestos de integridade. |

Na raiz do repositório, execute a suíte de contratos:

```text
python -B -m unittest discover -s tests/contracts -p "test_*.py"
```

O CI verifica Windows e Linux com Python 3.11 e 3.14. A Change 00009 registra o contrato da 0.7.0, a evidência automatizada e os cenários do teste humano como registros distintos. [SPEC da Change 00009](specs/changes/00009-portoes-genericos-de-fase/spec.md) · [Suíte executada](specs/changes/00009-portoes-genericos-de-fase/evidence/implementation/suite.log) · [Roteiro de teste humano](specs/changes/00009-portoes-genericos-de-fase/quickstart.md)

## Licença e autoria

Projeto de código aberto sob a [licença MIT](LICENSE). Desenvolvido por Rômulo Penha. © 2026 Rômulo Penha.

## Configurar o PATH por script

No Windows, execute `configurar-path.bat`. O script define `SPECFLOW_HOME` para a pasta onde ele está, preserva as entradas existentes do Path do usuário e acrescenta `%SPECFLOW_HOME%\bin`. Feche e reabra os terminais e confira `specflow --version`.

No Linux ou macOS, execute `source ./configurar-path.sh` no terminal atual. O script prepara `SPECFLOW_HOME` e acrescenta `bin` ao Path dessa sessão. Abra um terminal novo e repita o comando para outra sessão.
