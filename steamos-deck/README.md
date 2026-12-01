# Configuração de Workstation DevOps/SRE para SteamOS (Steam Deck)

Playbook do Ansible para provisionar um ambiente DevOps/SRE no **SteamOS 3** (Steam Deck, Modo Desktop com KDE Plasma). Usa o sistema que já vem no Steam Deck, **sem trocar de sistema**, e instala o mesmo conjunto de ferramentas dos playbooks do [Ubuntu Desktop](../ubuntu-26.04-desktop/README.md), adaptado às regras do SteamOS.

> **Estado:** validado apenas em sintaxe e no `ansible-lint`. Ainda **não foi executado em um Steam Deck real**; rode primeiro com `--check` e leia a seção [Limitações Conhecidas](#limitações-conhecidas).

## A regra do SteamOS: só o `/home` sobrevive

O SteamOS tem o sistema (`/usr`) **somente leitura**. Dá para destravar com `steamos-readonly disable` e instalar com `pacman`, mas **a próxima atualização do SteamOS apaga tudo** o que foi instalado assim. Por isso este playbook **nunca** instala pacotes no sistema: tudo vai para o `/home`, que as atualizações não tocam.

| No Ubuntu Desktop | No SteamOS (este playbook) | Onde fica |
|-------------------|-----------------------------|-----------|
| Pacotes `apt` de terminal e repositórios de terceiros | **Homebrew**, instalado pelo playbook | `/home/linuxbrew/.linuxbrew` |
| Snaps e `.deb` de aplicativos | **Flatpak no usuário** (`--user`), sem root | `~/.local/share/flatpak` |
| Docker Engine | **Podman** (já vem no SteamOS) + `docker` CLI do Homebrew apontando para ele | socket em `/run/user/<uid>/podman` |
| VS Code (`.deb`) | **VS Code em Flatpak** | `~/.local/share/flatpak` |
| Claude Desktop e Antigravity (`.deb`) | **distrobox** (contêiner Ubuntu ou Fedora), com atalho no menu | `~/.local/share/containers` |
| zsh do `apt` + `chsh` | **zsh do Homebrew**, aberto pelo `~/.bashrc` nos terminais | `/home/linuxbrew` |
| k3s instalado no host | **k3d** (k3s em contêineres) | `~/.local/share/containers` |
| `apt upgrade` | não existe: o SteamOS é atualizado pelo Steam | — |
| Pastas de aplicativos do GNOME | **Submenus no lançador do KDE Plasma** | `~/.config/menus` |

## Conjunto de Ferramentas Instaladas

### Terminal (Homebrew)
- `bat`, `btop`, `eza`, `fd`, `fzf`, `ripgrep`, `zoxide`, `direnv`, `git-delta` (pager do git), `jq`, `yq`, `tmux`, `vim`, `tree`, `wget`, `whois`, `ncdu`, `iftop`, `mtr`, `nmap`, `speedtest-cli`, `fastfetch`, `shellcheck`, `yamllint`, `zsh`

### DevOps/SRE
- Homebrew: Terraform, `kubectl`, `k3d`, `k9s`, `kubectx`/`kubens`, Helm, Argo CD CLI, GitHub CLI, `docker` CLI e `docker-compose`
- Podman do SteamOS como motor de contêineres, com o socket de usuário ligado e o `DOCKER_HOST` apontando para ele
- Em `~/.local/bin`: Claude Code
- Distrobox Ubuntu 24.04 (`claude-desktop`): Claude Desktop, exportado para o menu de aplicativos
- Opcional, distrobox Fedora (`antigravity`): Antigravity

### Ambiente Shell
- Zsh, Oh My Zsh, Powerlevel10k e os mesmos plugins, `.zshrc` e `devops.zsh` dos playbooks do Ubuntu
- No lugar dos atalhos de `apt`, há atalhos de Flatpak no usuário (`fp-install`, `fp-update`...) e de distrobox (`box`, `boxes`)

### Aplicações de Desktop (Flatpak no usuário)
- Google Chrome, Sublime Text, Bruno, Flameshot, KRDC, Visual Studio Code

### Fontes
- Meslo Nerd Fonts em `~/.local/share/fonts`

## Requisitos

- Steam Deck com **SteamOS 3** (amd64), no **Modo Desktop** (no Modo Jogo: botão Steam → *Ligar/Desligar* → *Mudar para o Modo Desktop*)
- **Senha definida para o usuário `deck`.** Ele vem sem senha, e o playbook precisa do `sudo` uma vez, para criar a pasta do Homebrew. Abra o Konsole e rode:

```bash
passwd
```

- Conexão com a internet

> Rode como **usuário comum** (`deck`), nunca com `sudo ansible-playbook`: o Homebrew recusa execução como root. A senha do `sudo` é pedida no início.

## Instalando o Ansible

O SteamOS não tem o Homebrew ainda (o playbook é que instala), então o Ansible vai num ambiente virtual do Python, dentro do `/home`. O pacote `ansible` já inclui as coleções `community.general` e `ansible.posix`:

```bash
python3 -m venv ~/.venvs/ansible
```

```bash
~/.venvs/ansible/bin/pip install --upgrade pip ansible
```

```bash
source ~/.venvs/ansible/bin/activate && ansible --version
```

## Como Executar

Rode de dentro da pasta `steamos-deck`, para que o `ansible.cfg` seja carregado (ele já pede a senha do `sudo`).

Primeiro uma simulação:

```bash
ansible-playbook steamos-deck-setup.yml --check
```

Depois a execução real:

```bash
ansible-playbook steamos-deck-setup.yml
```

**Não há reboot nem segunda execução**: nada é instalado no sistema. No fim, feche e abra o Konsole para entrar no zsh.

## Variáveis

| Variável | Padrão | Efeito |
|----------|--------|--------|
| `configure_podman_socket` | `true` | Liga o `podman.socket` do usuário; o `docker` CLI, o compose e o k3d falam com o Podman |
| `use_zsh` | `true` | Instala Oh My Zsh e faz o `~/.bashrc` abrir o zsh do Homebrew nos terminais |
| `install_vscode_flatpak` | `true` | VS Code em Flatpak |
| `install_claude_desktop` | `true` | Claude Desktop num distrobox Ubuntu, com atalho no menu |
| `install_antigravity` | `false` | Antigravity num distrobox Fedora, com atalho no menu |
| `run_system_update` | `false` | Roda `flatpak update --user` e `brew upgrade` |
| `configure_passwordless_sudo` | `false` | Cria `/etc/sudoers.d/90-wheel-nopasswd` |
| `configure_kde_menu` | `true` | Cria os submenus DevOps, Remote Access e Media no lançador do KDE Plasma |

Tags disponíveis: `brew`, `podman`, `flatpak`, `claude-code`, `claude-desktop`, `antigravity`, `shell`, `kde-menu`. Exemplo, só os Flatpaks:

```bash
ansible-playbook steamos-deck-setup.yml --tags flatpak
```

## Reexecução (Pula o que Já Está Instalado)

| Ferramenta | Como detecta que já está instalada |
|------------|------------------------------------|
| Homebrew | `/home/linuxbrew/.linuxbrew/bin/brew` já existe |
| Pacotes do Homebrew | módulo `community.general.homebrew` |
| Flatpaks | módulo `community.general.flatpak` (`--user`) |
| Claude Code, Oh My Zsh | `creates:` no binário ou diretório |
| Claude Desktop, Antigravity | `distrobox list`, pacote já instalado no contêiner e atalho já exportado |
| Fontes Meslo | arquivo de destino já existe (`get_url`) |
| `.zshrc` e `devops.zsh` | regravados a cada execução (`backup: true` no `.zshrc`); use o `~/.zshrc.local` para personalizar |
| Bloco do zsh no `~/.bashrc` | bloco com marcadores (`blockinfile`), não duplica |

## Pós-Instalação

### Fonte do Terminal
No Konsole: *Configurações → Editar perfil atual → Aparência*, fonte `MesloLGS NF Regular`.

### Contêineres com o Podman
O `docker` CLI fala com o Podman pelo `DOCKER_HOST`, então os comandos de sempre funcionam:

```bash
docker run --rm hello-world
```

Para ficar no bash numa sessão (sem abrir o zsh): `NO_ZSH=1 bash`.

### Validar Ferramentas CLI

```bash
terraform version; kubectl version --client; gh --version; helm version; k3d version; argocd version --client; claude --version; docker version
```

## Limitações Conhecidas

- **Não testado em hardware real.** A sintaxe e o `ansible-lint` passam no CI, mas o playbook não foi executado num Steam Deck.
- **Podman e distrobox:** as versões recentes do SteamOS trazem os dois. Se faltarem, o playbook avisa e pula os contêineres (Claude Desktop, Antigravity e socket do Podman). Confira com `podman --version` e `distrobox --version`.
- **k3d no Podman é experimental** (a documentação do k3d diz isso). Se o cluster não subir, use o `kind`, que tem suporte melhor ao Podman, ou um cluster dentro de um distrobox.
- **VS Code em Flatpak fica na sandbox:** não enxerga o `kubectl`, o `terraform` e o `docker` do Homebrew. Para o terminal integrado usar o host, configure o perfil com `flatpak-spawn --host`, ou use o VS Code dentro de um distrobox.
- **`/etc` e as atualizações:** o sudo sem senha (`configure_passwordless_sudo`) grava em `/etc/sudoers.d`. O SteamOS costuma preservar o `/etc` nas atualizações, mas isso não é garantido como o `/home`. Se sumir, rode o playbook de novo.
- **Espaço em disco:** o Homebrew e os distroboxes ocupam alguns GB no `/home`. No Deck de 64 GB, confira antes com `df -h /home`.
- **Modo Jogo:** os submenus só aparecem no Modo Desktop. Apps do Flatpak podem ser adicionados ao Modo Jogo pelo Steam (*Adicionar um jogo não Steam*).
- **Fora do escopo (labs locais):** em relação aos playbooks do Ubuntu, não são instalados a stack KVM/libvirt e o `virt-manager`, o Vagrant, o PowerShell, o Node.js, o Rclone, o OBS Studio, o VLC, as CLIs de nuvem (Azure CLI, `kubelogin`, AWS CLI, Google Cloud CLI), o Azure Storage Explorer e os clientes de banco (`mongosh`, `psql`, `mysql`). Para um cliente de banco pontual, use um contêiner, por exemplo `docker run -it --rm postgres psql -h <host> -U <usuário>`.
