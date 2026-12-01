# Workstation Windows 11 com PowerShell 7 (DevOps / SRE)

## Visão Geral

Um script para o Windows 11 **Home e Pro**, focado no terminal: instala as CLIs de DevOps/SRE via winget, configura o PowerShell 7 e o Windows Terminal e implanta um perfil rápido com prompt nativo. Você escolhe o **terminal principal** de SRE/DevOps: o **PowerShell 7** no próprio Windows, com o Docker Desktop, ou o **WSL2** com Ubuntu, mais leve (veja [Terminal principal](#terminal-principal-powershell-7-ou-wsl2)). A Pro acrescenta o Hyper-V e as ferramentas de VM. O perfil e os scripts pessoais ficam em `%USERPROFILE%\.config\powershell`, fora do OneDrive.

| Arquivo | Função |
|---|---|
| `setup-windows.ps1` | Script único: instala o PowerShell 7 e configura a máquina em até 16 etapas, com resumo no final |
| `Microsoft.PowerShell_profile.ps1` | Perfil implantado pelo setup (precisa estar na mesma pasta) |

O `setup-windows.ps1` pode ser iniciado no Windows PowerShell 5.1 que já vem com o Windows. Nesse caso ele instala o PowerShell 7 x64 (pelo winget ou, sem winget, pelo MSI oficial do GitHub), desbloqueia os arquivos da pasta e se reabre no PowerShell 7 com os mesmos parâmetros, na mesma janela. Se você já estiver no PowerShell 7, ele vai direto para o setup.

> [!IMPORTANT]
> **Revise a lista de apps antes de rodar.** O setup instala **todos** os apps da lista `$WingetPackages` (jogos, navegadores, Slack, Teams, Zoom, CLIs de nuvem...) e o módulo Az. Abra o `setup-windows.ps1`, veja o que você realmente quer e **comente com `#`** a linha de cada app que não deseja instalar. Veja [Escolher os apps](#escolher-os-apps).
## Versão do Windows

No início, o script pergunta qual versão instalar e sugere a da edição detectada (Enter aceita):

```
Versão do Windows (detectada: Windows 11 Pro)
  1  Windows 11 Home  Ferramentas de DevOps, apps e aparência leve. O terminal é escolhido a seguir.
  2  Windows 11 Pro   Tudo da Home + Hyper-V, Área Restrita, Vagrant, Packer e Multipass.
  Opção [2]:
```

| | Home | Pro |
|---|---|---|
| Edições | Home e Pro | Pro, Enterprise e Education (com Hyper-V) |
| PowerShell 7 customizado e Windows Terminal | ✓ | ✓ |
| Apps de trabalho e pessoais (incluindo os jogos) | ✓ | ✓ |
| Remoção dos apps pré-instalados (LinkedIn, Paciência, Notícias, Family, Clipchamp...) e da pesquisa web do Bing | ✓ | ✓ |
| sudo do Windows, Finalizar Tarefa e painel de detalhes do Explorer | ✓ | ✓ |
| Aparência leve (sem animações, transparência e anúncios; Widgets ativos com o tempo) | ✓ | — |
| Terminal principal: PowerShell 7 + Docker Desktop, ou WSL2 com Ubuntu | ✓ | ✓ |
| Hyper-V (plataforma, Gerenciador `virtmgmt.msc` e módulo do PowerShell) | — | ✓ |
| Área Restrita do Windows (Windows Sandbox) | — | ✓ |
| Seu usuário no grupo Administradores do Hyper-V (VMs sem abrir como admin) | — | ✓ |
| Vagrant (provider padrão: Hyper-V), Packer e Multipass | — | ✓ |

Numa máquina Pro dá para escolher a Home mesmo assim (opção 1), para ter uma instalação mais leve. No Windows 11 Home a opção 2 aparece como indisponível, porque o Home não tem Hyper-V.

Para não perguntar, use `-Versao Home` ou `-Versao Pro`; sem terminal interativo, vale a versão da edição detectada.

## Terminal principal: PowerShell 7 ou WSL2

Depois da versão, o script pergunta qual será o seu terminal de trabalho. As duas opções servem para estudar e trabalhar com SRE/DevOps; a diferença é **onde as ferramentas moram**.

```
Terminal principal de SRE/DevOps
  1  PowerShell 7  As ferramentas de DevOps no próprio Windows + Docker Desktop e k3d. Sem Ubuntu.
  2  WSL2 (leve)   Ubuntu no WSL2 com Docker Engine, k3s e as ferramentas (playbook ubuntu-26.04-wsl2).
                   Sem Docker Desktop; no Windows ficam só o PowerShell 7, o Terminal, o git e os apps.
  Opção [1]:
```

| | 1. PowerShell 7 | 2. WSL2 (leve) |
|---|---|---|
| Terminal padrão do Windows Terminal | PowerShell 7 | Ubuntu |
| Onde ficam kubectl, Helm, Terraform, k9s, Argo CD... | no Windows (winget) | no Ubuntu ([playbook ubuntu-26.04-wsl2](../ubuntu-26.04-wsl2/README.md)) |
| Docker | **Docker Desktop** (interface gráfica; licença paga em empresa grande) | **Docker Engine** dentro do Ubuntu (sem interface, sem licença) |
| Kubernetes local | k3s em contêineres do Docker Desktop (k3d) | k3s no Ubuntu |
| Consumo de memória | maior: o Docker Desktop tem a própria VM e a interface | menor: uma VM só (o Ubuntu), sem interface |
| No Windows ficam | tudo | PowerShell 7, Windows Terminal, git, VS Code, Claude e os apps |
| Bom para | quem administra Windows, AD e Azure no dia a dia e quer tudo num lugar só | quem quer o ambiente igual ao dos servidores Linux, ou uma máquina mais leve |

**Por que o WSL2 é mais leve:** o Docker Desktop roda uma VM própria (a distro `docker-desktop`) e uma interface gráfica em Electron. No WSL2, o Docker Engine roda dentro do mesmo Ubuntu onde você trabalha: uma VM só, sem interface, e os comandos (`docker`, `kubectl`, `terraform`) são os mesmos que você vai usar nos servidores Linux.

**Pode trocar depois:** rode o setup de novo com a outra opção. Nada do que já foi instalado é removido.

Para não perguntar, use `-Terminal PowerShell` ou `-Terminal WSL2`; sem terminal interativo, vale o PowerShell.

## Configuração do WSL (.wslconfig)

Nas versões Home e Pro (e no Enterprise), o setup grava o `%USERPROFILE%\.wslconfig`. Ele vale para o Ubuntu (terminal WSL2) ou para a distro do Docker Desktop (terminal PowerShell 7):

```ini
[wsl2]
networkingMode=mirrored    # o WSL usa o IP e as portas do Windows (localhost nos dois sentidos)
dnsTunneling=true          # DNS resolvido pelo Windows: funciona com VPN e proxy
autoProxy=true             # o WSL herda o proxy configurado no Windows
firewall=true              # regras do Firewall do Windows valem também para o WSL
memory=6GB                 # veja a tabela abaixo
processors=6               # até 6, sem passar dos processadores da máquina

[general]
instanceIdleTimeout=-1     # mantém o WSL ligado quando ocioso: terminal instantâneo

[experimental]
autoMemoryReclaim=gradual  # devolve ao Windows a memória de cache que o WSL não usa
sparseVhd=true             # o disco virtual encolhe quando você apaga imagens e clusters
```

### Limite de memória

| Máquina | Memória do WSL |
|---|---|
| Padrão | **6 GB**, sem passar da metade da RAM (ex.: 4 GB num PC de 8 GB) |
| Com `-WslMemoryGB <n>` | **n GB** |

As chaves acima são reaplicadas a cada execução do setup (com backup do arquivo anterior em `.wslconfig.bak-<data>`). Outras chaves que você adicionar no arquivo são mantidas. As mudanças valem depois de `wsl --shutdown` ou de reiniciar o Windows.

## Requisitos

- Windows 11 Home ou Pro (24H2 ou superior para o `sudo` do Windows); a versão Pro precisa do Pro, Enterprise ou Education
- Conta com permissão de administrador
- winget (App Installer da Microsoft Store)
- Virtualização habilitada na BIOS (WSL2, Docker Desktop e Hyper-V)
- Terminal PowerShell 7: o Docker Desktop é gratuito para uso pessoal, educação e empresas pequenas; empresas maiores precisam de assinatura. O terminal WSL2 usa o Docker Engine, sem licença
- Conexão ativa com a Internet

## Como Executar

1. Baixe ou clone este repositório (ex.: `C:\Setup\workstation-setup`).
2. **Revise os apps:** abra o `setup-windows.ps1` e comente com `#` os apps que não quer instalar (veja [Escolher os apps](#escolher-os-apps)).
3. Abra o **Windows PowerShell como Administrador** e rode:

```powershell
cd C:\Setup\workstation-setup\windows-11
powershell -ExecutionPolicy Bypass -File .\setup-windows.ps1
```

4. Reinicie o Windows ao final, se o resumo pedir.
5. Siga o [Primeiro uso](#primeiro-uso).

### Parâmetros

| Parâmetro | Uso |
|---|---|
| `-Versao Perguntar\|Home\|Pro` | Versão do Windows (padrão: pergunta no início) |
| `-Terminal Perguntar\|PowerShell\|WSL2` | Terminal principal (padrão: pergunta no início). Veja [Terminal principal](#terminal-principal-powershell-7-ou-wsl2) |
| `-WslMemoryGB <n>` | Memória do WSL em GB (padrão: 6 GB, sem passar da metade da RAM). Veja [Limite de memória](#limite-de-memória) |
| `-SkipApps` | Não instala o grupo "Pessoal / Opcional" |
| `-UpgradeAll` | Também roda `winget upgrade --all` |
| `-SkipWindowsFeatures` | Não mexe nos recursos do Windows |
| `-SkipProfile` | Não implanta o perfil |
| `-RemoveX86` | Remove o PowerShell 7 de 32 bits, se existir |

## Etapas do Setup

1. **Pré-requisitos**: Windows 11, dispositivo, versão, winget, reinicialização pendente, ExecutionPolicy e PSGallery.
2. **Recursos do Windows**: WSL e Plataforma de Máquina Virtual; na Pro também Hyper-V e Área Restrita; Cliente Telnet nas duas.
3. **WSL2**: `wsl --update` e WSL 2 como padrão. No terminal WSL2, instala o Ubuntu 26.04 (sem abrir); no PowerShell 7, nenhuma distro.
4. **Configuração do WSL**: grava o `.wslconfig` com rede espelhada, DNS e proxy do Windows, limites de memória e processadores, recuperação de memória e disco esparso (veja [Configuração do WSL](#configuração-do-wsl-wslconfig)).
5. **Remover apps pré-instalados**: LinkedIn, Paciência, Notícias (Microsoft Start), Pesquisa do Bing, Hub de Comentários, Family Safety, Clipchamp, Notas Autoadesivas, Clima, Dicas, Teams, Outlook (novo), To Do, Whiteboard, Power Automate, Assistência Rápida, Spotify, TikTok, WhatsApp e outros, do usuário e da imagem do Windows. Também desliga a pesquisa web do Bing no Iniciar e impede que o Windows reinstale apps sugeridos.
6. **Ferramentas e aplicativos (winget)**: os grupos das duas versões e os da versão escolhida. No terminal WSL2, pula os grupos Kubernetes e Docker Desktop e o Terraform, Argo CD, k9s e Helm, que ficam no Ubuntu.
7. **Docker Desktop e k3d** (terminal PowerShell 7): seu usuário no grupo `docker-users`.
8. **CLIs do Kubernetes (GitHub Releases)** (terminal PowerShell 7): `kubeseal` e `kubectl-argo-rollouts`, que não estão no winget.
9. **Hyper-V e VMs** (Pro): grupo Administradores do Hyper-V e o Hyper-V como provider padrão do Vagrant.
10. **Ajustes de desenvolvedor**: Finalizar Tarefa na barra de tarefas, `sudo` do Windows ativado (modo inline), painel de detalhes do Explorer com a pré-visualização da imagem (`Alt+Shift+P`), extensões e arquivos ocultos visíveis, caminhos longos, modo de desenvolvedor e defaults do git.
11. **Aparência leve** (Home): efeitos visuais em melhor desempenho (mantendo a suavização de fontes e as miniaturas), sem transparência, sem atraso nos apps de inicialização e sem sugestões e anúncios no Iniciar. Os Widgets continuam ativos, com o tempo na barra de tarefas. Vale no próximo login.
12. **Fonte Nerd Font**: MesloLGM Nerd Font.
13. **Módulos do PowerShell**: PSReadLine, Terminal-Icons, PSFzf, CompletionPredictor e Az, instalados para todos os usuários (em Arquivos de Programas, fora de Documentos e do OneDrive).
14. **Windows Terminal**: perfil padrão PowerShell 7 ou Ubuntu (conforme o terminal) e a Nerd Font (com backup do `settings.json`).
15. **Perfil do PowerShell**: copia o perfil para `%USERPROFILE%\.config\powershell` (com backup), desbloqueia o arquivo, cria o `profile.local.ps1` e a pasta `scripts`, e grava o carregador na pasta do PowerShell (veja [Onde fica o perfil](#onde-fica-o-perfil)).
16. **Atualizar aplicativos**: só com `-UpgradeAll`.

A saída do winget fica em `%TEMP%\setup-windows-<data>\winget.log`.

## Pacotes

A lista `$WingetPackages` segue a mesma ordem da lista antiga do Chocolatey, com o nome do pacote do Chocolatey comentado ao lado de cada Id do winget.

| Grupo | Versão | Pacotes |
|---|---|---|
| Trabalho / DevOps / SRE | Home e Pro | Cursor, Vagrant, Azure CLI, Azure Storage Explorer, Slack, Teams, VS Code, Antigravity, Claude Code (CLI), Claude (app desktop), Git, Terraform, AWS CLI, Argo CD CLI, k9s, Helm, Bruno, Grok CLI, kubelogin, Google Cloud SDK |
| Pessoal / Opcional | Home e Pro | Discord, Epic Games, Steam, CCleaner, Zoom, Chrome, Firefox, Valorant (servidor BR), Google Drive, OBS Studio, Notion, Obsidian, WebView2 Runtime, Sublime Text 4, TreeSize Free, Roblox, Flameshot 12.1.0 |
| Terminal e shell | Home e Pro | PowerShell 7, Windows Terminal, GitHub CLI, Neovim, fzf, zoxide, eza, ripgrep, fd, bat, delta, jq, yq, Oh My Posh (só para instalar a Nerd Font) |
| Kubernetes | Home e Pro, só terminal PowerShell 7 | kubectl, kubectx, kubens, stern, Headlamp |
| Docker Desktop | Home e Pro, só terminal PowerShell 7 | Docker Desktop, k3d |
| Virtualização | Pro | Vagrant, Packer, Multipass |

O módulo Az do PowerShell (`azurepowershell`) fica na lista `$PSModules` e também é instalado; comente a linha dele se não usar Azure (ele é grande). O driver e o app da NVIDIA não estão no winget. Para fazer um grupo entrar só numa versão, adicione-o em `$EditionGroups`. Um item no formato `Id@versão` instala essa versão e faz um `winget pin`. O Valorant tem um pacote por servidor: troque o sufixo de `RiotGames.Valorant.BR` se precisar.
### Escolher os apps

Por padrão **todos os apps estão ativos**. Antes de rodar, abra o `setup-windows.ps1` e revise a lista `$WingetPackages`: comente cada app que você não quer. Cada app fica numa linha, com o nome do pacote no Chocolatey ao lado:

- **Para não instalar** um app, comente a linha com `#` no início.
- **Para instalar** um app comentado, apague o `#`.

```powershell
'Pessoal / Opcional' = @(
    'Valve.Steam'                            # steam: será instalado
    # 'Zoom.Zoom'                            # zoom: comentado, não será instalado
    # 'Piriform.CCleaner'                    # ccleaner: comentado, não será instalado
    'Notion.Notion'                          # notion: será instalado
)
```

Para não instalar nada do grupo "Pessoal / Opcional", use `-SkipApps`. Os apps já instalados não são removidos quando você comenta a linha.

### Rodar de novo

O setup pode ser executado quantas vezes quiser: o que já está instalado ou configurado é pulado (`já instalado` / `já configurado`) e nada é reinstalado. Os apps só são atualizados com `-UpgradeAll`.

- Cada instalação do winget tem limite de 20 minutos (`$WingetInstallTimeoutMinutes`). Alguns instaladores, como os de launchers de jogos, abrem o app e não terminam; passado o limite, o instalador é encerrado, o app aparece como falha no resumo e o setup segue para o próximo.
- Sem acesso ao GitHub, o kubeseal e o kubectl-argo-rollouts já instalados são mantidos, com um aviso.
- Se o Oh My Posh estiver comentado, a etapa da Nerd Font é pulada com um aviso.

Os apps pré-instalados que o setup remove ficam na lista `$BloatwareApps`, do mesmo jeito: para **manter** um deles (ex.: Relógio ou Media Player), comente a linha. Loja, Calculadora, Fotos, Bloco de Notas, Paint, Ferramenta de Captura, Câmera, Terminal, Edge e os apps do Xbox nunca são removidos. Um app removido pode ser reinstalado pela Microsoft Store. O pacote `MSTeams` é o Teams novo, pessoal e corporativo, e `Microsoft.OutlookForWindows` é o novo Outlook: num PC em que você usa um deles no trabalho, comente a linha. O Microsoft 365 (hub do Office) vem comentado e não é removido.

## Perfil do PowerShell 7

- **Prompt nativo** com hora, RAM, contexto do kubectl, GCP, Azure, AWS, pasta e status do git, sem Oh My Posh.
- **Autocompletar** com cache semanal para kubectl (e `k`), helm, gh e kind, além do Azure CLI.
- **PSReadLine** com predição em lista e histórico/arquivos com fzf (`Ctrl+r` / `Ctrl+t`).
- **Atalhos** de git e Kubernetes (`kgp`, `kev`, `kbad`, `ksecret`, `knetshoot`…).
- **Troca de conta** com fzf: `awsp`, `azsub` e `gcpp`.
- **Git Bash sem WSL e sem a console do Git Bash**: `gbash` abre o bash do Git for Windows na mesma janela; `gbash script.sh` e `gbash -c 'comando'` rodam e voltam para o PowerShell.

Personalizações vão no `profile.local.ps1`, na mesma pasta do perfil. O setup nunca sobrescreve esse arquivo.

### Onde fica o perfil

Tudo fica no disco local, em `%USERPROFILE%\.config\powershell`, e nada no OneDrive:

| Caminho | Conteúdo |
|---|---|
| `Microsoft.PowerShell_profile.ps1` | O perfil, sobrescrito a cada execução do setup (com backup) |
| `profile.local.ps1` | Suas customizações |
| `scripts\` | Scripts pessoais usados pelo perfil (ex.: `aleonx.ps1`) |

O PowerShell só procura o perfil do usuário em `Documentos\PowerShell`, que o OneDrive costuma redirecionar. Por isso o setup grava um carregador de três linhas no perfil de todos os usuários (`$PSHOME\Microsoft.PowerShell_profile.ps1`, em Arquivos de Programas), que só carrega o perfil local de quem abriu o terminal. Um perfil antigo deste setup em `Documentos\PowerShell` é renomeado para `.bak-<data>` e o `profile.local.ps1` de lá é copiado para a pasta nova.

### Lab de Kubernetes (k3s e Argo CD)

No terminal PowerShell 7, o k3s roda em contêineres do Docker Desktop (k3d), no contexto `k3d-lab` do kubectl. No terminal WSL2, o lab fica no Ubuntu: veja o [README do ubuntu-26.04-wsl2](../ubuntu-26.04-wsl2/README.md).

| Comando | Função |
|---|---|
| `k3s-up` / `k3s-down` / `k3s-status` | Liga, desliga e mostra o cluster. O primeiro `k3s-up` cria o cluster `lab` (o Docker Desktop precisa estar aberto) |
| `lab-argocd` | Argo CD, Sealed Secrets e Argo Rollouts como Applications do Argo CD (`-Grafana` inclui o kube-prometheus-stack) |
| `argocd-ui`, `argocd-pass`, `argocd-login` | Argo CD em `https://localhost:8080` |
| `rollouts-ui` | Dashboard do Argo Rollouts em `http://localhost:3100` |
| `grafana-ui` | Grafana em `http://localhost:3000`, se o add-on estiver ligado |

Com o cluster ligado, `kubectl`, `k9s`, `helm`, `argocd`, `kubeseal`, `kubectl argo rollouts` e o Headlamp do Windows acessam o cluster pelo `localhost`.

## Primeiro uso

### Terminal WSL2

1. Reinicie o Windows, se o resumo pedir.
2. Abra o **Ubuntu** pelo menu Iniciar e crie seu usuário e senha do Linux.
3. Dentro do Ubuntu, siga o [README do ubuntu-26.04-wsl2](../ubuntu-26.04-wsl2/README.md) para rodar o playbook (Docker Engine, k3s, kubectl, Terraform, zsh...).
4. Rode este setup de novo (`-Terminal WSL2`): agora o Windows Terminal já conhece o Ubuntu, e ele vira o perfil padrão.

### Terminal PowerShell 7

1. Faça logoff e login (ou reinicie), para valer o grupo `docker-users`.
2. Abra o **Docker Desktop** uma vez, aceite os termos e espere ele ficar pronto. Em *Settings › General*, desmarque *Start Docker Desktop when you sign in* para ele só ocupar memória quando você usar.
3. No PowerShell 7:

```powershell
k3s-up        # cria o cluster "lab" na primeira vez; depois só o religa
lab-argocd    # Argo CD, Sealed Secrets e Argo Rollouts
argocd-ui     # abre o Argo CD em https://localhost:8080
```

Ao terminar, `k3s-down` para o cluster; fechar o Docker Desktop libera a memória.

Na versão Pro, o Hyper-V abre em `virtmgmt.msc`, o `multipass launch --name lab` cria uma VM Ubuntu e a Área Restrita fica no menu Iniciar.

## Licença

Distribuído sob a [Licença MIT](./LICENSE).
