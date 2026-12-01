# Configuração de Workstation

[![YAML Lint & Syntax Validation](https://github.com/aleknots/workstation-setup/actions/workflows/yaml-lint.yml/badge.svg?branch=main)](https://github.com/aleknots/workstation-setup/actions/workflows/yaml-lint.yml)
![Ansible](https://img.shields.io/badge/Ansible-Automation-EE0000?logo=ansible&logoColor=white)
![WSL2](https://img.shields.io/badge/WSL2-Ubuntu%2026.04-4E1A3D?logo=linux&logoColor=white)
![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04%20%7C%2026.04%20%7C%2026.10-E95420?logo=ubuntu&logoColor=white)
![Windows 11](https://img.shields.io/badge/Windows-11%20Home%20%7C%20Pro-0078D4?logo=windows&logoColor=white)
![PowerShell 7](https://img.shields.io/badge/PowerShell-7-5391FE?logo=powershell&logoColor=white)
![Licença](https://img.shields.io/badge/License-MIT-green.svg)

Playbooks e scripts automatizados para configuração de workstation no Windows 11 (Home e Pro), Ubuntu Desktop, Ubuntu no WSL2 e Steam Deck (SteamOS), sob medida para o conjunto de ferramentas de DevOps e SRE.

## Subprojetos

| Subprojeto | Caminho | Ponto de Entrada |
|---------|---------|-------------------|
| Windows 11 (Home e Pro) | [windows-11](./windows-11/README.md) | `windows-11/setup-windows.ps1` |
| PowerShell 7 (só o terminal) | [powershell-7](./powershell-7/README.md) | `powershell-7/setup-powershell.ps1` |
| Ubuntu 24.04 Desktop | [ubuntu-24.04-desktop](./ubuntu-24.04-desktop/README.md) | `ubuntu-24.04-desktop/ubuntu-desktop-setup.yml` |
| Ubuntu 26.04 Desktop | [ubuntu-26.04-desktop](./ubuntu-26.04-desktop/README.md) | `ubuntu-26.04-desktop/ubuntu-desktop-setup.yml` |
| Ubuntu 26.10 Desktop | [ubuntu-26.10-desktop](./ubuntu-26.10-desktop/README.md) | `ubuntu-26.10-desktop/ubuntu-desktop-setup.yml` |
| Ubuntu 26.04 WSL2 | [ubuntu-26.04-wsl2](./ubuntu-26.04-wsl2/README.md) | `ubuntu-26.04-wsl2/ubuntu-wsl-setup.yml` |
| SteamOS (Steam Deck) | [steamos-deck](./steamos-deck/README.md) | `steamos-deck/steamos-deck-setup.yml` |
| Extras | [extras](./extras/README.md) | Guias de Documentação e Utilitários |

## Qual Usar

| Máquina | Subprojeto |
|---------|------------|
| Notebook/desktop Linux de trabalho (recomendado) | [ubuntu-26.04-desktop](./ubuntu-26.04-desktop/README.md) (LTS) |
| Quer a versão mais nova do Ubuntu | [ubuntu-26.10-desktop](./ubuntu-26.10-desktop/README.md) (não LTS, 9 meses de suporte) |
| Ainda no Ubuntu 24.04 | [ubuntu-24.04-desktop](./ubuntu-24.04-desktop/README.md) |
| Windows com o PowerShell 7 como terminal principal (com Docker Desktop) | [windows-11](./windows-11/README.md), opção de terminal 1 |
| Windows mais leve, com Ubuntu no WSL2 como terminal principal (Docker Engine, sem Docker Desktop; inclusive atrás de proxy corporativo) | [windows-11](./windows-11/README.md), opção de terminal 2, e depois [ubuntu-26.04-wsl2](./ubuntu-26.04-wsl2/README.md) |
| Windows onde só o terminal importa | [powershell-7](./powershell-7/README.md) |
| Steam Deck com SteamOS | [steamos-deck](./steamos-deck/README.md) |

## Padrão Comum

Todos os subprojetos seguem as mesmas regras, para o ambiente ser o mesmo em qualquer máquina:

- **Uma ferramenta por função.** `btop` (não `htop`/`glances`), `ripgrep` (não `ag`), `curl` (não `httpie`), `iproute2` (não `net-tools`), `eza`, `bat`, `fd`, `fzf`, `zoxide`, `direnv` e `git-delta` como pager do git.
- **kubectx e kubens como ferramentas, sem alias.** Instalados pelo gerenciador de pacotes (apt, Homebrew ou winget), com completions. Sem argumento, abrem a lista no `fzf`; `kubectx -` volta ao contexto anterior.
- **Um só `kubectl` no PATH.** O `kubelogin` é baixado da release, sem o `kubectl` extra do `az aks install-cli`.
- **Shell gerenciado.** No Linux, o `~/.zshrc` e o `~/.oh-my-zsh/custom/devops.zsh` são regravados a cada execução (o `.zshrc` anterior fica em backup) e as personalizações ficam em `~/.zshrc.local`. No PowerShell, o perfil é gerenciado e as personalizações ficam em `profile.local.ps1`.
- **Aliases que os plugins do Oh My Zsh já dão (`git`, `docker`, `kubectl`) não são repetidos.** O `devops.zsh` só tem o que falta: `kev`, `kbad`, `ksecret`, `knetshoot`, troca de conta de nuvem com fzf (`awsp`, `azsub`, `gcpp`) e o lab local (`k3s-up`/`k3s-down` no Ubuntu e no WSL2; o SteamOS usa o `k3d`).
- **Reexecução segura.** Rodar de novo pula o que já está instalado e só atualiza a configuração. Para aplicar só o shell: `ansible-playbook <playbook>.yml --tags shell`.

## Notas Importantes

- **Script do Windows 11**: Script único para Home e Pro, executado num PowerShell elevado (Executar como Administrador). Instala o PowerShell 7 e pergunta no início a versão, Home ou Pro (a Pro acrescenta Hyper-V, Área Restrita, Vagrant, Packer e Multipass), e o **terminal principal**: PowerShell 7 com as ferramentas no Windows e o Docker Desktop, ou WSL2 com Ubuntu, Docker Engine e k3s, mais leve e sem Docker Desktop. Apps, jogos e CLIs de nuvem entram nas duas versões e vêm todos ativos: **revise a lista de apps e comente os que não quiser antes de rodar**.
- **Script do PowerShell 7**: Só a parte do terminal do script do Windows 11: PowerShell 7, as CLIs de DevOps/SRE e Kubernetes, oh-my-posh com o tema `pixelrobots-az-custom`, Nerd Font e o perfil, sem recursos do Windows, WSL, Docker Desktop nem apps pessoais.
- **Playbooks do Ubuntu Desktop**: Destinados para instalações de desktop Linux nativas / bare-metal (não WSL2).
- **Reexecução dos playbooks Ubuntu**: Todos podem ser executados de novo com segurança; o que já está instalado é pulado. Todos instalam o Claude Code (tag `claude-code`).
- **Ubuntu 26.10 Desktop**: Versão intermediária (não LTS). Alguns repositórios de terceiros ainda não publicam a suite `stonking`, então o playbook usa as suites `resolute` (26.04) ou `noble` (24.04) onde necessário — veja o [README do subprojeto](./ubuntu-26.10-desktop/README.md#diferenças-em-relação-ao-playbook-2604).
- **Playbook do WSL2**: Provisiona o Ubuntu 26.04 LTS executando dentro do WSL2 com integração nativa do Docker Engine.

## Validação (03/12/2026)

**Automática, a cada push (GitHub Actions):** `yamllint`, `ansible-playbook --syntax-check` de cada playbook e `ansible-lint` (ansible-core 2.22, ansible-lint 26.11). Os cinco playbooks passam sem nenhum aviso, no perfil `production`.

**O que já foi executado de verdade e o que ainda não:**

| Pasta | Sintaxe e lint | Executado |
| --- | --- | --- |
| `ubuntu-26.04-wsl2` | sim | sim, num container `ubuntu:26.04` atrás de proxy corporativo, sem as tags `wsl`, `docker`, `k3s` e `upgrade` (exigem o WSL e o systemd de verdade) |
| `ubuntu-24.04-desktop` | sim | não |
| `ubuntu-26.04-desktop` | sim | não |
| `ubuntu-26.10-desktop` | sim | não |
| `steamos-deck` | sim | não: nunca rodou num Steam Deck real (veja o aviso no README da pasta) |
| `windows-11` | sintaxe do `setup-windows.ps1` | não: precisa de um Windows 11 com PowerShell elevado |
| `powershell-7` | sintaxe do `setup-powershell.ps1` e do `uninstall-powershell.ps1` | não |

Os perfis `Microsoft.PowerShell_profile.ps1` usam operadores do PowerShell 7 (`??`); confira a sintaxe deles no `pwsh`, não no Windows PowerShell 5.1.

**Correções desta revisão:**
- O túnel do SSH pelo proxy agora instala `openssh-client` e `netcat-openbsd` antes de gravar `/etc/ssh/ssh_config.d/`, que não existe em instalações mínimas.
- `ubuntu-26.04-wsl2`: a extração do `gitstatusd` não depende mais de "o download mudou"; o `unarchive` já compara o conteúdo e só extrai o que mudou. As exceções que ficaram (`update-ca-certificates` fora de handler, Oh My Zsh sem versão fixa) estão comentadas no playbook com o motivo.

## Licença

Distribuído sob a [Licença MIT](./LICENSE).
