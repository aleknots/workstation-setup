# Configuração de Workstation DevOps/SRE para Ubuntu 26.04 no WSL2 com Docker Engine Nativo

Playbook do Ansible para provisionar uma distribuição Ubuntu 26.04 LTS executando dentro do WSL2, sob medida para fluxos de trabalho de DevOps, SRE, automação e focados em terminal, contando com Docker Engine nativo rodando diretamente dentro do Linux sem necessitar do Docker Desktop no Windows.

## Objetivo

Prepara um ambiente leve de desenvolvimento WSL2 com:
- Utilitários de terminal & ferramentas de diagnóstico de rede
- CLIs de nuvem, Kubernetes, IaC e segurança
- Zsh + Oh My Zsh + tema Powerlevel10k
- Docker Engine executando nativamente dentro do Ubuntu no WSL2, iniciado sob demanda
- Inicialização rápida do WSL (serviços desnecessários desligados e PATH do Windows enxuto)

## Conjunto de Ferramentas Instaladas

### Núcleo do Sistema & Utilitários
- Shell e produtividade: `git`, `git-delta`, `jq`, `fzf`, `ripgrep`, `fd`, `bat`, `eza`, `zoxide`, `direnv`, `entr`, `tmux`, `vim`, `tree`, `pv`, `plocate`
- Monitoramento e troubleshooting: `btop`, `iftop`, `iotop`, `ncdu`, `lsof`, `strace`, `sysstat`, `fastfetch`
- Rede: `curl`, `wget`, `mtr`, `traceroute`, `nmap`, `tcpdump`, `ipcalc`, `socat`, `netcat`, `dig`, `whois`, `speedtest-cli`
- Clientes de banco: `mysql-client`, `postgresql-client`

### DevOps/SRE & Engenharia de Nuvem
- AWS CLI v2, Azure CLI, Google Cloud CLI (com `gke-gcloud-auth-plugin`)
- Terraform (repositório HashiCorp), `tflint`, `sops`, `age`
- `kubectl`, Helm, `k9s`, `k3s`, `kubectx`, `kubens`, `stern`, `helmfile`, Argo CD CLI, `kubelogin`
- `kubeseal` (Sealed Secrets) e o plugin `kubectl argo rollouts`
- `trivy`, `hadolint`, `shellcheck`, `yamllint`, `dive`
- MongoDB Database Tools, `mongosh`
- `pre-commit` e `ansible-lint` via `pipx`
- Claude Code (CLI de IA da Anthropic, instalado em `~/.local/bin/claude`; tags `tools` e `claude-code`)

As ferramentas distribuídas pelo GitHub Releases são baixadas na última versão (ou na versão fixada em `github_tools`) e só são baixadas de novo quando sai uma versão nova. Os completions do zsh são instalados junto.

### Docker Nativo no WSL2
- Docker Engine, Docker CLI, `containerd`, Plugin Docker Compose, Docker Buildx
- Rotação de logs e BuildKit em `/etc/docker/daemon.json`
- Docker sob demanda: sobe no primeiro comando `docker` (via `docker.socket`), não no boot
- `systemd` habilitado no WSL via `/etc/wsl.conf`

### Ambiente Shell
- Zsh, Oh My Zsh, Powerlevel10k (com o `gitstatusd` já baixado, sem depender da rede ao abrir o terminal)
- Plugins: `git`, `gh`, `docker`, `docker-compose`, `kubectl`, `helm`, `terraform`, `aws`, `azure`, `gcloud`, `fzf`, `zoxide`, `direnv`, `sudo`, `extract`, `colored-man-pages`, `command-not-found`, `zsh-autosuggestions`, `zsh-syntax-highlighting`, `zsh-completions`
- Aliases e funções em `~/.oh-my-zsh/custom/devops.zsh`: `kev`, `kbad`, `ksecret`, `knetshoot`, `ansible-env`, troca de conta com fzf (`awsp`, `azsub`, `gcpp`)
- `BROWSER=explorer.exe` (logins do `gh`, `az` etc. abrem no navegador do Windows) e Homebrew carregado automaticamente se instalado
- Defaults do git (rebase no pull, `delta` como pager, `zdiff3`)

## Requisitos

- Windows 11 com WSL2 habilitado
- Ubuntu 26.04 instalado no WSL2
- Acesso `sudo` dentro da distribuição & conexão ativa com a internet
- Ansible instalado no WSL (o pacote `ansible` já inclui as collections `community.general` e `ansible.posix`)

## Instalando Ansible no WSL

```bash
sudo apt update
sudo apt install -y python3-venv
python3 -m venv ~/.venvs/ansible
source ~/.venvs/ansible/bin/activate
pip install --upgrade pip
pip install ansible
ansible --version
```

Em cada terminal novo, ative o venv antes de rodar o playbook: `source ~/.venvs/ansible/bin/activate`.

## Como Executar

Execute dentro da distribuição Ubuntu no WSL, na pasta deste playbook (o `-K` pede a senha do `sudo`):

```bash
ansible-playbook ubuntu-wsl-setup.yml -K
```

O playbook roda em `localhost` com conexão local e não precisa de inventário nem de `ansible.cfg`, então funciona tanto num clone dentro do Linux quanto em `/mnt/c/...`.

Para rodar só uma parte, use as tags:

```bash
ansible-playbook ubuntu-wsl-setup.yml -K --tags tools
ansible-playbook ubuntu-wsl-setup.yml -K --skip-tags upgrade
```

Tags disponíveis: `proxy`, `base`, `upgrade`, `wsl`, `repos`, `vendor`, `docker`, `k3s`, `cloud`, `tools`, `claude-code`, `shell`, `git`.

O playbook pode ser executado de novo a qualquer momento: o que já está instalado é pulado. Pacotes apt são checados pelo próprio módulo, o AWS CLI pela existência de `/usr/local/bin/aws`, as ferramentas do GitHub Releases pela versão registrada (só baixam de novo quando sai versão nova) e o Claude Code e o k3s pela existência de `~/.local/bin/claude` e `/usr/local/bin/k3s`. O `~/.zshrc` é gerenciado pelo playbook (com backup); personalizações vão em `~/.zshrc.local`.

### Rede corporativa com proxy

Se a rede só sai para a internet por um proxy, passe o endereço na primeira execução. Se o proxy faz inspeção TLS (reassina o HTTPS com uma CA da empresa), passe também a CA em PEM, exportada do Windows:

```bash
https_proxy=http://proxy.empresa:3128 ansible-playbook ubuntu-wsl-setup.yml -K \
  -e '{"corporate_ca_files": ["/mnt/c/Users/<usuario>/corporate-root-ca.crt"]}'
```

Com o proxy, o playbook:
- repassa o proxy para todas as tarefas, inclusive as que usam `sudo`;
- configura o apt (`/etc/apt/apt.conf.d/95proxy`), o sudo (`/etc/sudoers.d/proxy`) e o Docker daemon;
- exporta as variáveis em `/etc/profile.d/proxy.sh`, lido pelo bash e pelo `~/.zshrc`;
- leva o SSH do GitHub, GitLab, Azure DevOps e Bitbucket por túnel no proxy (`/etc/ssh/ssh_config.d/50-corporate-proxy.conf`, lista em `ssh_proxy_hosts`). A regra só vale quando o proxy responde, então fora da VPN o SSH sai direto. No GitLab, use `altssh.gitlab.com` porta 443, porque o proxy não libera `gitlab.com:22`.

O `ping` para a internet não funciona na VPN: o proxy só carrega HTTP/HTTPS e a rede não resolve nomes públicos. Para testar acesso, use `curl -I https://site`.

As CAs entram no repositório do Ubuntu, e `/etc/profile.d/corporate-ca.sh` aponta Python, pip, Node, AWS CLI e gcloud para ele. Nas execuções seguintes o proxy já vem do ambiente. Para reaplicar só essa parte: `--tags proxy`.

No Windows, o `.wslconfig` com rede espelhada, DNS e proxy do Windows (`networkingMode=mirrored`, `dnsTunneling`, `autoProxy`) é criado pelo setup do Windows.

### Variáveis úteis

| Variável | Padrão | Uso |
|---|---|---|
| `k8s_minor` | `v1.36` | Canal do `kubectl` em `pkgs.k8s.io` |
| `hashicorp_packages` | `[terraform]` | Pacotes do repositório HashiCorp |
| `docker_on_demand` | `true` | `false` volta a iniciar o Docker no boot |
| `k3s_enable_on_boot` | `false` | `true` sobe o k3s no boot |
| `k3s_channel` | `stable` | Canal de versão do k3s (`stable`, `latest` ou `v1.36`) |
| `k3s_lab` | `false` | `true` instala o Argo CD e os add-ons no k3s |
| `k3s_lab_addons` | Sealed Secrets e Argo Rollouts | Add-ons do lab; o `kube-prometheus-stack` fica desligado |
| `wsl_append_windows_path` | `false` | `true` coloca todo o PATH do Windows no WSL |
| `git_user_name` / `git_user_email` | vazio | Identidade global do git || `proxy_url` | `$https_proxy` | Proxy corporativo |
| `corporate_ca_files` | `[]` | CAs da inspeção TLS (PEM) para o repositório do Ubuntu |
| `ssh_proxy_hosts` | GitHub, GitLab, Azure DevOps, Bitbucket | Hosts cujo SSH sai pelo proxy |

## Etapas de Execução

O playbook:
1. Valida se o sistema hospedeiro roda Ubuntu 26.04 no WSL2 e usa o `sudo` clássico quando disponível (o 26.04 vem com `sudo-rs`).
2. Configura o proxy e as CAs corporativas (apt, sudo, shells), quando houver.
3. Instala os pacotes base e ajusta limites de `inotify` (k3s, IDEs).
4. Configura o `/etc/wsl.conf` e desliga serviços sem uso no WSL (`snapd`, `wsl-pro`, `lm-sensors`, `landscape-client`).
5. Configura os repositórios deb822. Quando um fornecedor ainda não publica pacotes para o 26.04, usa os do 24.04 automaticamente.
6. Instala Docker, kubectl, Helm, Terraform, `gh`, CLIs de nuvem e ferramentas do MongoDB.
7. Instala o k3s (parado, fora do boot) como cluster Kubernetes local.
8. Instala as ferramentas do GitHub Releases, o AWS CLI v2 e o Claude Code.
9. Com `-e k3s_lab=true`: liga o k3s, grava `~/.kube/k3s.yaml` e instala o Argo CD e os add-ons do lab.
10. Configura Zsh, Oh My Zsh, Powerlevel10k, plugins, git e define o shell padrão.

## Pós-Instalação

### Reiniciar Distribuição WSL
Feche o terminal e execute no Windows PowerShell / CMD:

```powershell
wsl --shutdown
```

Em seguida, reabra o Ubuntu no WSL e rode `p10k configure`.

### Autenticar o Claude Code
Na primeira execução, o `claude` mostra um link de login para abrir no navegador do Windows (conta Claude Pro/Max ou Console da Anthropic):
```bash
claude
```
O binário se atualiza sozinho em segundo plano. Para checar a instalação, use `claude doctor`.

### Testar Docker Engine
```bash
docker version
docker run hello-world
```

O primeiro comando `docker` depois de abrir o WSL leva alguns segundos porque inicia o daemon. Contêineres com `restart: always` só voltam a subir depois desse primeiro comando.

### Usar o k3s (cluster Kubernetes local)
O k3s substitui o Kind. Ele é instalado **parado e fora do boot**, para não consumir memória nem ocupar as portas 80/443/6443 sem necessidade. Para usar:

```bash
sudo systemctl start k3s
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
kubectl get nodes
```

O kubeconfig `/etc/rancher/k3s/k3s.yaml` é gerado na primeira subida, legível pelo seu usuário (modo `0640`, grupo do usuário), sem precisar de `sudo`. Ele não substitui o `~/.kube/config`, então os contextos de AKS/EKS/GKE continuam intactos.

Para parar o cluster (o `systemctl stop` sozinho deixa os contêineres rodando):

```bash
sudo systemctl stop k3s && sudo /usr/local/bin/k3s-killall.sh
```

Para o k3s subir sempre no boot, rode o playbook com `-e k3s_enable_on_boot=true`. Para desinstalar: `sudo /usr/local/bin/k3s-uninstall.sh`.

O zsh tem atalhos para isso:

| Comando | Função |
|---|---|
| `k3s-up` | Liga o k3s, grava `~/.kube/k3s.yaml` (contexto `k3s`) e lista os nós |
| `k3s-down` | Desliga o k3s e encerra os contêineres, liberando a memória |
| `k3s-status` | Mostra se o k3s está ligado e lista os nós |

O `~/.kube/k3s.yaml` entra no `KUBECONFIG` junto com o `~/.kube/config`, então o contexto `k3s` aparece no `kubectx` ao lado dos clusters de nuvem.

### Lab de Kubernetes com Argo CD

Para montar um lab GitOps sobre o k3s, rode o playbook com o lab ativado:

```bash
ansible-playbook ubuntu-wsl-setup.yml --tags k3s -e k3s_lab=true
```

O playbook liga o k3s, instala o Argo CD no namespace `argocd` e registra os add-ons como *Applications* do Argo CD. O próprio Argo CD instala e mantém cada um:

| Add-on | Padrão | Para quê |
|---|---|---|
| Sealed Secrets | Ligado | Guardar secrets criptografados no Git (`kubeseal`) |
| Argo Rollouts | Ligado | Deploys canary e blue-green, com dashboard |
| kube-prometheus-stack | Desligado | Prometheus e Grafana; usa ~1 GB a mais de RAM |

Para mudar os add-ons, passe os três (o `-e` substitui o dicionário inteiro):

```bash
ansible-playbook ubuntu-wsl-setup.yml --tags k3s -e k3s_lab=true \
  -e '{"k3s_lab_addons": {"sealed-secrets": true, "argo-rollouts": true, "kube-prometheus-stack": true}}'
```

| Comando | Função |
|---|---|
| `argocd-ui` | Interface do Argo CD em `https://localhost:8080` (abre também no navegador do Windows) e a senha do `admin` |
| `argocd-pass` / `argocd-login` | Senha inicial do `admin` / login do CLI `argocd` sem port-forward |
| `rollouts-ui` | Dashboard do Argo Rollouts em `http://localhost:3100` |
| `grafana-ui` | Grafana em `http://localhost:3000` (`admin`/`admin`), se o add-on estiver ligado |

No Windows, o perfil do PowerShell 7 do [windows-11](../windows-11/README.md) tem os mesmos comandos e controla o k3s do WSL sem abrir o Ubuntu.

### Confirmar Shell Padrão
```bash
echo $SHELL
```

Saída esperada:
```bash
/usr/bin/zsh
```

## Notas Importantes

- Projetado para Ubuntu 26.04 rodando no WSL2.
- Utiliza Docker Engine nativo dentro do Linux sem Docker Desktop no Windows. Se a integração WSL do Docker Desktop estiver ativa, o playbook avisa.
- Com `wsl_append_windows_path: false`, só as pastas úteis do Windows entram no PATH do zsh (`code`, `explorer.exe`, `clip.exe`, `pwsh.exe` continuam funcionando).
- Personalizações do shell vão em `~/.zshrc.local`, que o playbook nunca sobrescreve.
- Requer `systemd` habilitado no WSL e reinicialização via `wsl --shutdown` após a conclusão.
