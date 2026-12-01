# PowerShell 7 para DevOps / SRE

## Visão Geral

Instala e configura só o PowerShell: o PowerShell 7, as ferramentas de DevOps/SRE do setup do [Windows 11](../windows-11/README.md), o oh-my-posh com o tema `pixelrobots-az-custom` e o perfil. Não mexe em recursos do Windows, WSL, Docker Desktop, apps pessoais nem remove apps nativos; para isso, use o setup da pasta `windows-11`.

| Arquivo | Função |
|---|---|
| `setup-powershell.ps1` | Instala o PowerShell 7 e as ferramentas e implanta o perfil e o tema |
| `uninstall-powershell.ps1` | Desfaz o setup (para quem passa a usar as ferramentas só no WSL) |
| `Microsoft.PowerShell_profile.ps1` | Perfil implantado pelo setup (prompt, atalhos, autocompletar) |
| `pixelrobots-az-custom.omp.json` | Tema do oh-my-posh, com o mesmo visual do prompt nativo do perfil |

## Como Executar

Abra o **Windows PowerShell como Administrador** (pelo Terminal ou pelo menu Iniciar; não use o PowerShell ISE) e rode:

```powershell
cd <pasta do repositório>\powershell-7
powershell -ExecutionPolicy Bypass -File .\setup-powershell.ps1
```

O script pode ser iniciado no Windows PowerShell 5.1 que vem com o Windows: ele instala o PowerShell 7 x64 (pelo winget ou, se o winget falhar, pelo MSI oficial do GitHub) e continua o setup nele. Se você já estiver no PowerShell 7, ele vai direto para o setup. Ao final, abra uma nova aba do Windows Terminal.

O setup pode ser executado quantas vezes quiser: o que já está instalado ou configurado é pulado.

### Parâmetros

| Parâmetro | Uso |
|---|---|
| `-Prompt Native\|OhMyPosh` | Quem desenha o prompt (padrão: `Native`). Veja [Prompt e tema](#prompt-e-tema) |
| `-UpgradeAll` | Também roda `winget upgrade --all` |
| `-SkipProfile` | Não implanta o perfil e o tema |
| `-RemoveX86` | Remove o PowerShell 7 de 32 bits, se existir |

## O que é instalado

| Grupo | Pacotes |
|---|---|
| Terminal e shell | PowerShell 7, Windows Terminal, GitHub CLI, Neovim, fzf, zoxide, eza, ripgrep, fd, bat, delta, jq, yq, oh-my-posh |
| Kubernetes | kubectl, kubectx, kubens, stern, Headlamp |
| DevOps / SRE | VS Code, Antigravity, Claude Code, Claude (app desktop), Git, Terraform, Argo CD CLI, k9s, Helm |
| GitHub Releases | kubeseal e kubectl-argo-rollouts (não estão no winget) |
| Módulos do PowerShell | PSReadLine, Terminal-Icons, PSFzf, CompletionPredictor e Az, para todos os usuários (fora de Documentos e do OneDrive) |

A lista `$WingetPackages` é a mesma do setup do Windows 11, com os mesmos itens comentados (Azure CLI, AWS CLI, Google Cloud SDK, kubelogin, Bruno...). Para instalar um deles, tire o `#` da linha; para não instalar um app, comente a linha.

O setup também:

- instala a **MesloLGM Nerd Font** (pelo oh-my-posh), necessária para os ícones do prompt;
- deixa o **PowerShell 7 como padrão** no Windows Terminal, com a Nerd Font (com backup do `settings.json`);
- grava a **configuração global do git** (branch `main`, rebase no pull, delta como pager, caminhos longos).

## Perfil

Tudo fica no disco local, em `%USERPROFILE%\.config\powershell`, e nada no OneDrive:

| Caminho | Conteúdo |
|---|---|
| `Microsoft.PowerShell_profile.ps1` | O perfil, sobrescrito a cada execução do setup (com backup) |
| `profile.local.ps1` | Suas customizações; o setup nunca sobrescreve este arquivo |
| `themes\pixelrobots-az-custom.omp.json` | O tema do oh-my-posh |
| `scripts\` | Scripts pessoais usados pelo perfil (ex.: `aleonx.ps1`) |

O PowerShell só procura o perfil do usuário em `Documentos\PowerShell`, que o OneDrive costuma redirecionar. Por isso o setup grava um carregador de três linhas no perfil de todos os usuários (`$PSHOME\Microsoft.PowerShell_profile.ps1`), que só carrega o perfil local de quem abriu o terminal.

O perfil traz o prompt, autocompletar com cache (kubectl, helm, gh), PSReadLine com predição, histórico e arquivos com fzf (`Ctrl+r` / `Ctrl+t`), atalhos de git e Kubernetes (`kgp`, `kev`, `kbad`, `ksecret`...), troca de conta com fzf (`awsp`, `azsub`, `gcpp`) e o `gbash`, que abre o bash do Git for Windows na mesma janela.

O setup do Windows 11 implanta o perfil no mesmo lugar: rodar um depois do outro vale a versão do último.

## Prompt e tema

O prompt tem três linhas: hora, RAM e contextos de nuvem (Kubernetes, GCP, Azure, AWS); a pasta e o status do git; e o indicador de administrador e de erro do último comando.

Ele pode ser desenhado de dois jeitos, com o mesmo visual:

| | Nativo (padrão) | oh-my-posh |
|---|---|---|
| Quem desenha | O próprio perfil | O `oh-my-posh.exe`, com o tema `pixelrobots-az-custom.omp.json` |
| Velocidade | Instantâneo | Cerca de 0,5 s a mais por prompt |
| Como escolher | `-Prompt Native` | `-Prompt OhMyPosh`, ou `$PromptEngine = 'oh-my-posh'` no `profile.local.ps1` |

Para voltar ao prompt nativo, apague a linha `$PromptEngine = 'oh-my-posh'` do `profile.local.ps1`. As mudanças valem numa nova aba do terminal.

## Como Desinstalar

O `uninstall-powershell.ps1` remove o PowerShell 7 e tudo o que está instalado nele, para quem passa a usar as ferramentas só no WSL. Com `-IncludeTools`, ele também desfaz o resto do setup (CLIs, Git e configurações). Ele roda no Windows PowerShell 5.1, que faz parte do Windows e não é removido; se for iniciado no PowerShell 7, ele se reabre no 5.1.

Primeiro simule (não altera nada e não precisa de administrador):

```powershell
cd <pasta do repositório>\powershell-7
powershell -ExecutionPolicy Bypass -File .\uninstall-powershell.ps1 -WhatIf
```

Depois rode em um **Windows PowerShell aberto como Administrador** com a sua própria conta (ele pede confirmação):

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall-powershell.ps1
```

Por padrão, só o PowerShell 7. Na ordem, ele:

1. faz backup do perfil (`%USERPROFILE%\powershell-backup-<data>.zip`, sem os módulos);
2. troca o perfil padrão do Windows Terminal do PowerShell 7 para o WSL (com backup do `settings.json`);
3. remove o carregador do perfil e **todos os módulos e scripts instalados no PowerShell 7**, em `Program Files\PowerShell`, `Program Files (x86)\PowerShell` e `Documentos\PowerShell`, seja qual for a ferramenta que os instalou;
4. apaga as pastas do perfil e os caches do PowerShell 7;
5. desinstala o PowerShell 7 x64 e x86 (winget, MSI, Microsoft Store e o neoPackage da TI) e apaga o que sobrar das pastas dele em `Program Files`.

Com `-IncludeTools`, ele também:

- desfaz na configuração global do git só as chaves que ainda têm o valor do setup;
- remove o kubeseal, o kubectl-argo-rollouts e a pasta `DevTools\bin` do PATH;
- desinstala os pacotes do winget (os do setup e também Flux, kind, kubelogin, Vagrant e o Git for Windows) e o Git distribuído pela TI (neoPackage);
- remove o PowerShell ISE e desativa o PowerShell 2.0, se existirem.

O Windows PowerShell 5.1 e os módulos dele (Pester, PackageManagement, PowerShellGet, PSReadLine 2.0) fazem parte do Windows e ficam.

> **Atenção:** o Claude Code no Windows usa o PowerShell 7 e o Git Bash. Rode o script fora dele. Com `-IncludeTools`, o git do WSL também perde o Git Credential Manager do Windows: configure outro helper de credenciais no WSL (por exemplo, `gh auth setup-git`).

| Parâmetro | Uso |
|---|---|
| `-WhatIf` | Só mostra o que seria removido |
| `-IncludeTools` | Também remove as ferramentas e configurações do setup que não ficam dentro do PowerShell 7 (lista acima) |
| `-IncludeApps` | Com `-IncludeTools`: também remove os apps que ficam por padrão porque são usados com o WSL: Windows Terminal, VS Code, Antigravity, Claude e Claude Code |
| `-RemoveFont` | Também remove a MesloLGM Nerd Font. Por padrão ela fica: o prompt do WSL é desenhado pelo Windows Terminal e precisa dela |
| `-KeepCorporate` | Não remove os pacotes distribuídos pela TI (neoPackage do PowerShell e do Git) nem o PowerShell 7 x86. Sem ele, esses pacotes são removidos, mas a distribuição de software da empresa pode reinstalá-los |
| `-KeepUserFiles` | Não apaga as pastas do perfil e os caches |
| `-Force` | Não pede confirmação |

Se a elevação (UAC) usar outra conta de administrador, o winget e as pastas do perfil passam a ser os dessa outra conta e os pacotes instalados no escopo do usuário não são encontrados.

## Licença

Distribuído sob a [Licença MIT](../LICENSE).
