# Configuração de Workstation DevOps/SRE para Ubuntu 26.10 Desktop

Playbook do Ansible para provisionar um ambiente Ubuntu 26.10 Desktop (Stonking Stingray) sob medida para DevOps, SRE, engenharia de nuvem, automação, conteinerização, virtualização e produtividade no desktop.

Este playbook foi projetado para instalação local em desktop Ubuntu nativo e inclui utilitários de terminal, repositórios deb822 de terceiros, Docker Engine, ferramentas de Kubernetes, CLIs de nuvem, Terraform, PowerShell, ferramentas do MongoDB, aplicações de desktop e um ambiente Zsh com Oh My Zsh e Powerlevel10k.

> **Atenção:** o Ubuntu 26.10 é uma versão intermediária (não LTS), com suporte de 9 meses. Para estações de longo prazo, prefira o [Ubuntu 26.04 LTS](../ubuntu-26.04-desktop/README.md).

## Conjunto de Ferramentas Instaladas

### Núcleo do Sistema & Utilitários
Uma ferramenta por função (mesmas listas do `ubuntu-26.04-wsl2`, exceto o `speedtest-cli`, que não existe no 26.10):
- Shell e produtividade: `git`, `git-delta` (pager do git), `jq`, `fzf`, `ripgrep`, `fd`, `bat`, `eza`, `zoxide`, `direnv`, `entr`, `pv`, `plocate`, `tmux`, `vim`, `tree`
- Monitoramento e troubleshooting: `btop`, `fastfetch`, `iftop`, `iotop`, `lsof`, `ncdu`, `strace`, `sysstat`
- Rede: `curl`, `wget`, `bind9-dnsutils`, `ipcalc`, `ping`, `mtr`, `netcat-openbsd`, `nmap`, `socat`, `tcpdump`, `traceroute`, `whois`, `rsync`, `openssh-client` (`ip`/`ss` vêm do `iproute2`)
- Lint e segredos: `shellcheck`, `yamllint`, `age`
- Clientes de banco: `mysql-client`, `postgresql-client`
- Python: `python3-venv`, `pipx`

Ficaram de fora por duplicarem outra ferramenta: `htop` e `glances` (→ `btop`), `silversearcher-ag` (→ `ripgrep`), `net-tools` (→ `iproute2`), `httpie` (→ `curl`), `nala` (→ `apt`), `ssh` (instalava o servidor SSH; fica só o `openssh-client`), `fonts-powerline` (→ Meslo Nerd Font), `nodejs`/`npm`.

### DevOps/SRE & Engenharia de Nuvem
- Claude Code (CLI de IA da Anthropic, instalado em `~/.local/bin/claude`)
- Terraform, PowerShell, Azure CLI, `kubelogin`, AWS CLI v2, `yq`, Rclone, MongoDB Database Tools, `mongosh`
- Docker Engine, Plugin Docker Compose, Docker Buildx
- `kubectl`, `k9s`, `kubectx`/`kubens` (pacote apt, com completions), `k3s`, Vagrant, Helm, Flux CLI, Argo CD CLI, GitHub CLI, Google Cloud CLI

### Ambiente Shell
- Zsh, Oh My Zsh, Powerlevel10k
- Plugins: `git`, `gh`, `docker`, `docker-compose`, `kubectl`, `helm`, `terraform`, `aws`, `azure`, `gcloud`, `fzf`, `zoxide`, `direnv`, `sudo`, `extract`, `colored-man-pages`, `command-not-found`, `zsh-autosuggestions`, `zsh-syntax-highlighting` (`zsh-completions` entra no `fpath`)
- `~/.zshrc` e `~/.oh-my-zsh/custom/devops.zsh` gerenciados pelo playbook (mesmo modelo do `ubuntu-26.04-wsl2`); personalizações em `~/.zshrc.local`
- Aliases e funções em `devops.zsh`: `kev`, `kbad`, `ksecret`, `knetshoot`, `k3s-up`/`k3s-down`/`k3s-status`, `ansible-env`, `va`/`mkvenv`, troca de conta com fzf (`awsp`, `azsub`, `gcpp`). Os aliases dos plugins `git`, `docker` e `kubectl` não são repetidos

### Virtualização & Ferramentas de Desktop
- Stack KVM (`qemu-system-x86`), `libvirt`, `virt-manager`
- `gnome-tweaks`, `gnome-shell-extension-manager`, `gnome-browser-connector`, `tilix`, `flameshot`, `obs-studio`, `vlc`
- Fontes Fira Code e Meslo Nerd Fonts

### Aplicações de Desktop
- Claude Desktop (beta Linux, repositório apt oficial da Anthropic, com a impressão digital da chave conferida) e Antigravity (IDE do Google, repositório apt oficial)
- Google Chrome, Visual Studio Code, Sublime Text, Rclone Browser, Bruno (cliente de API), Notion Desktop, Azure Storage Explorer

## Diferenças em Relação ao Playbook 26.04

Os playbooks 26.04 e 26.10 são iguais, com as mesmas listas de pacotes, o mesmo shell e as mesmas ferramentas. Só mudam:

| Item | 26.04 LTS | 26.10 |
|------|-----------|-------|
| Validação de versão | `^26\.04` | `^26\.10` |
| Repositório Docker | `resolute` (nativo) | `stonking` (nativo, via `ubuntu_codename`) |
| `speedtest-cli` | instalado | não existe no repositório 26.10 |

Os dois usam `lts_suite: resolute` para HashiCorp e Azure CLI (não há suite `stonking`) e `legacy_lts_suite: noble` para PowerShell e MongoDB (`powershell` e `mongosh` ainda não são publicados para 26.04/26.10). Quando um fornecedor passar a publicar a suite nova, basta ajustar essas variáveis no topo do playbook.

## Requisitos

- Ubuntu 26.10 Desktop (bare-metal ou VM local)
- Privilégios de `sudo` & conexão ativa com a internet
- Ansible & coleção `community.general` instalados

> **sudo-rs:** o Ubuntu 26.10 usa `sudo-rs` como `/usr/bin/sudo`. O prompt de senha dele (`[sudo: ...] Senha:`) não é reconhecido pelo Ansible e a execução trava com `Timed out waiting for become success or become password prompt`. Por isso o playbook detecta o `/usr/bin/sudo.ws`, o sudo clássico que continua instalado pelo pacote `sudo`, e o usa no `become` (mesma abordagem do playbook WSL2). Confira com `ls -l /usr/bin/sudo.ws`; se não existir, instale com `sudo apt install -y sudo`.
>
> O inventário fica em `inventory.ini` (apenas `localhost` com conexão local). Rode os comandos de dentro da pasta `ubuntu-26.10-desktop` para que o `ansible.cfg` seja carregado.

## Instalando o Ansible

O Python 3.14 do Ubuntu 26.10 não traz o `venv` instalado por padrão, por isso o `python3-venv` é obrigatório:

```bash
sudo apt update
sudo apt install -y python3-venv python3-pip sshpass git
python3 -m venv ~/pyenv
source ~/pyenv/bin/activate
pip install --upgrade pip
pip install ansible
ansible-galaxy collection install community.general
ansible --version
```

Alternativa sem virtualenv, usando o pacote da distribuição:

```bash
sudo apt install -y ansible
```

## Como Executar

Clone o repositório e entre no diretório do subprojeto (o `ansible.cfg` local define o inventário `localhost`):

```bash
git clone https://github.com/aleknots/workstation-setup.git
cd workstation-setup/ubuntu-26.10-desktop
```

Execute com prompt de senha do `sudo` (o `ansible.cfg` já habilita `become_ask_pass`):

```bash
ansible-playbook ubuntu-desktop-setup.yml
```

ou como root, usando o Ansible do virtualenv:

```bash
sudo ~/pyenv/bin/ansible-playbook ubuntu-desktop-setup.yml
```

Para validar antes de executar:

```bash
ansible-playbook ubuntu-desktop-setup.yml --syntax-check
```

Para pular a instalação do Claude Code, do Claude Desktop ou do Antigravity:

```bash
ansible-playbook ubuntu-desktop-setup.yml --skip-tags claude-code,claude-desktop,antigravity
```

## Variáveis Configuráveis

| Variável | Padrão | Descrição |
|----------|--------|-----------|
| `configure_passwordless_sudo` | `false` | Configura `NOPASSWD` para o grupo `sudo` (veja [Sudo sem Senha](#sudo-sem-senha-opcional)) |
| `configure_gnome_app_folders` | `true` | Cria pastas de aplicativos no GNOME (DevOps, Cloud, Remote Access, Media) |
| `kubernetes_version` | `v1.37` | Versão do repositório `pkgs.k8s.io` |
| `k3s_enable_on_boot` | `false` | Sobe o k3s no boot (veja [Usar o k3s](#usar-o-k3s-cluster-kubernetes-local)) |
| `k3s_channel` | `stable` | Canal de versão do k3s (`stable`, `latest` ou `v1.36`) |
| `lts_suite` | `resolute` | Suite usada para HashiCorp e Azure CLI |
| `legacy_lts_suite` | `noble` | Suite usada para PowerShell e MongoDB |

Exemplo:

```bash
ansible-playbook ubuntu-desktop-setup.yml -e configure_passwordless_sudo=true
```

## Reexecução (Pula o que Já Está Instalado)

O playbook pode ser executado de novo a qualquer momento: ferramentas que já estão instaladas são puladas (aparecem como `ok` ou `skipping`), sem baixar nem reinstalar nada.

| Ferramenta | Como detecta que já está instalada |
|------------|------------------------------------|
| Pacotes apt (base, Docker, Terraform, kubectl, Chrome, VS Code, Claude Desktop, Antigravity...) | `state: present` do módulo apt |
| Snaps (Bruno, Notion, Storage Explorer, Google Cloud CLI) | módulo `community.general.snap` |
| Rclone, Vagrant | `dpkg-query -W <pacote>` |
| AWS CLI v2 | existência de `/usr/local/bin/aws` |
| K9s | existência de `~/.local/bin/k9s` |
| kubelogin | existência de `/usr/local/bin/kubelogin` |
| Helm, Flux, k3s, Claude Code, Oh My Zsh | `creates:` no binário ou diretório |
| yq, Argo CD CLI, Rclone Browser, fontes Meslo | arquivo de destino já existe (`get_url`) |
| Powerlevel10k, plugins do zsh | repositório já clonado (`update: false`) |

O cache de fontes (`fc-cache`) só é refeito quando alguma fonte nova é baixada.

O que **sempre** roda em toda execução, de propósito:
- `apt dist-upgrade` (tarefa `Atualizar todos os pacotes do sistema`), para manter o sistema atualizado.
- `~/.zshrc` e `devops.zsh` (tag `shell`).
- Configurações leves e idempotentes: grupos do usuário, shell padrão, pastas do GNOME, `updatedb` e `autoremove`.

Para **forçar a reinstalação ou atualização** de uma ferramenta detectada por arquivo ou pacote, remova-a e rode o playbook de novo. Exemplos:

```bash
sudo rm /usr/local/bin/yq && ansible-playbook ubuntu-desktop-setup.yml
```

```bash
sudo apt-get remove -y rclone && ansible-playbook ubuntu-desktop-setup.yml
```

O `~/.zshrc` e o `~/.oh-my-zsh/custom/devops.zsh` são regravados em toda execução, para aliases novos chegarem às máquinas já configuradas. Quando o `.zshrc` muda, o anterior fica salvo ao lado como `~/.zshrc.<data>~`. Coloque suas personalizações no `~/.zshrc.local`, que o playbook nunca toca. Para aplicar só o shell:

```bash
ansible-playbook ubuntu-desktop-setup.yml --tags shell
```

Para rodar só uma parte, use as tags disponíveis (por exemplo, pular o Claude Code):

```bash
ansible-playbook ubuntu-desktop-setup.yml --skip-tags claude-code
```

## Sudo sem Senha (Opcional)

A tarefa `Configurar sudo sem senha para o grupo sudo` vem **desativada por padrão** e aparece como `skipping` na execução (é o `skipped=1` do resumo final). Ela só roda quando a variável `configure_passwordless_sudo` é `true`.

O motivo é segurança: com `NOPASSWD`, qualquer processo do seu usuário consegue virar root sem confirmação. Ative apenas em máquinas pessoais onde isso for aceitável.

Para ativar, execute o playbook passando a variável. O restante é idempotente, então só essa tarefa deve mudar algo:

```bash
cd ~/workstation-setup/ubuntu-26.10-desktop && ansible-playbook ubuntu-desktop-setup.yml -e configure_passwordless_sudo=true
```

Para executar a partir dessa tarefa, sem percorrer todas as anteriores (a detecção do `sudo.ws` fica nos `pre_tasks` e roda mesmo assim):

```bash
cd ~/workstation-setup/ubuntu-26.10-desktop && ansible-playbook ubuntu-desktop-setup.yml -e configure_passwordless_sudo=true --start-at-task "Configurar sudo sem senha para o grupo sudo"
```

O que a tarefa faz:
- Altera a linha `%sudo` do `/etc/sudoers` para `%sudo ALL=(ALL:ALL) NOPASSWD:ALL`.
- Valida o arquivo com `visudo -cf` antes de gravar, então um erro de sintaxe não chega a ser aplicado.
- Vale para o `sudo-rs` e para o `sudo.ws`, que leem o mesmo `/etc/sudoers`.

Depois de ativar, o Ansible continua perguntando a senha por causa do `become_ask_pass = True` no `ansible.cfg`. Basta apertar Enter no prompt, ou remover essa linha do `ansible.cfg`.

Para desfazer, edite com `sudo visudo` e volte a linha para:

```text
%sudo ALL=(ALL:ALL) ALL
```

## Etapas de Execução

O playbook:
1. Valida se o sistema hospedeiro roda Ubuntu 26.10 Desktop (não WSL2) e usa o `sudo` clássico quando disponível (o 26.10 vem com `sudo-rs`).
2. Configura keyrings, diretórios e preserva pacotes essenciais da sessão GNOME.
3. Instala ferramentas base do sistema, utilitários de terminal, CLIs de nuvem, Docker Engine e ferramentas de K8s.
4. Provisiona aplicações de desktop (VS Code, Chrome) e virtualização KVM.
5. Configura Zsh, Oh My Zsh, tema Powerlevel10k, plugins e aliases personalizados do shell.
6. Organiza os aplicativos em pastas no GNOME.

## Pós-Instalação

### Reiniciar Sessão do Usuário
Após a conclusão, faça logout e login novamente para aplicar:
- Permissões nos grupos de usuário `docker`, `kvm` e `libvirt`.
- Shell padrão `zsh`.

### Autenticar o Claude Code
Na primeira execução, o `claude` abre o login no navegador (conta Claude Pro/Max ou Console da Anthropic):
```bash
claude
```
O binário se atualiza sozinho em segundo plano. Para checar a instalação, use `claude doctor`.

### Configurar Fontes do Terminal
O terminal padrão do Ubuntu 26.10 é o Ptyxis (o Tilix também é instalado). Defina a fonte do seu terminal para:
```text
MesloLGS NF Regular
```

### Usar o k3s (cluster Kubernetes local)
O k3s substitui o Kind. Ele é instalado **parado e fora do boot**, para não consumir memória nem ocupar as portas 80/443/6443 sem necessidade. Para usar:

```bash
k3s-up       # sobe o k3s, cria o contexto "k3s" e mostra os nós
k3s-status   # mostra se está ativo e os nós
k3s-down     # para o k3s e os contêineres
```

O `k3s-up` copia o `/etc/rancher/k3s/k3s.yaml` para `~/.kube/k3s.yaml`, renomeando o contexto de `default` para `k3s`, e junta os dois arquivos no `KUBECONFIG`. O `~/.kube/config` não é alterado, então os contextos de AKS/EKS/GKE continuam intactos, e o `kubectx` lista todos juntos. Nos shells seguintes o `.zshrc` já monta o `KUBECONFIG` sozinho.

Para o k3s subir sempre no boot, rode o playbook com `-e k3s_enable_on_boot=true`. Para desinstalar: `sudo /usr/local/bin/k3s-uninstall.sh`.

### Kubernetes: contexto e namespace
O `kubectx` e o `kubens` são usados direto, sem alias. Sem argumento, abrem a lista no `fzf`; com TAB, completam os nomes:

```bash
kubectx            # escolhe o contexto no fzf
kubectx -          # volta ao contexto anterior
kubectx -c         # mostra o contexto atual
kubens monitoring  # troca o namespace do contexto atual
```

Os aliases antigos `kctx`, `kctxs` e `kctxc` saíram. Como o `.zshrc` agora é regravado em toda execução, eles somem também das máquinas já configuradas.

O kubelogin é baixado da release do GitHub. O playbook também apaga o `kubectl` extra que o `az aks install-cli` deixava em `/usr/local/bin`, por cima do `kubectl` do apt, e a instalação antiga do kubectx via git (`/opt/kubectx`).

### Validar Ferramentas CLI
```bash
terraform version
pwsh --version
kubectl version --client
kubectx -c
az version
aws --version
gh --version
helm version
argocd version --client
claude --version
docker run --rm hello-world
```
