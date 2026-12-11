# SpecFlow Skill v1.0.0 para Windows

Copie esta pasta inteira para um local fixo, como `D:\desenvolvimento\ia\specflow-skill`. Mantenha `bin` e `release` lado a lado. A versão 1.0.0 já vem selecionada.

## Adicionar o launcher ao Path

1. No menu Iniciar, procure **Editar as variáveis de ambiente da sua conta**. Se abrir a janela **Propriedades do Sistema**, clique em **Variáveis de Ambiente**.
2. Em **Variáveis de usuário**, clique em **Novo**. Crie `SPECFLOW_HOME` com o caminho da pasta copiada, como `D:\desenvolvimento\ia\specflow-skill`. Informe a pasta que contém `bin` e `release`, sem aspas.
3. Em **Variáveis de usuário**, selecione **Path**, clique em **Editar → Novo** e adicione `%SPECFLOW_HOME%\bin`. Preserve as demais entradas. Se houver uma entrada antiga do SpecFlow, deixe a nova acima dela.
4. Salve as alterações, feche os terminais abertos e abra um novo **Prompt de Comando**. Execute:

   ```cmd
   where.exe specflow
   specflow --version
   ```

O primeiro caminho listado deve apontar para o `bin` da pasta copiada. O comando de versão deve mostrar `SpecFlow Skill 1.0.0`. Se o terminal integrado do VS Code ainda herdar as variáveis antigas, feche e reabra o VS Code.

## Instalar em um projeto

Abra um terminal **na raiz do seu projeto** e escolha um comando:

| Cliente | Comando |
| --- | --- |
| Codex | `specflow init codex` |
| GitHub Copilot | `specflow init copilot` |
| Ambos | `specflow init` |

Rode `specflow doctor` para conferir a instalação. O launcher usa Windows PowerShell 5.1. Para criar Changes e executar verificações, disponibilize Python 3.11 ou superior no Path. Para abrir sessões pelo launcher, instale e autentique a CLI do cliente escolhido e confirme que seu executável está no Path.

A pasta inclui os dois ZIPs, o manifesto e os checksums. Consulte o [guia do launcher](release/1.0.0/instalacao-launcher.md) para comandos adicionais.

Distribuído sob a [licença MIT](LICENSE).
# specflow-skill-client
