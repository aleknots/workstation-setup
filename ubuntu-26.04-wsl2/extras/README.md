# Extras & Utility Reference (WSL2)

## Sudo Configuration & System Clean

Applies to Ubuntu running on WSL2:

- Configure passwordless `sudo` for administrative user group:

```text
%sudo ALL=(ALL:ALL) NOPASSWD:ALL
```

- Update `locate` database:

```bash
updatedb
```

- Clean unneeded package artifacts:

```bash
apt autoclean
apt autoremove
```

## Shell Configuration

The playbook manages the shell in two files, rewritten on every run (the previous `.zshrc` is kept as a timestamped backup next to it):

- `~/.zshrc`: Oh My Zsh, Powerlevel10k, plugins, history and PATH
- `~/.oh-my-zsh/custom/devops.zsh`: DevOps aliases and functions

Put personal customizations in `~/.zshrc.local`; the playbook never touches it. Aliases already provided by the Oh My Zsh plugins (`git`, `docker`, `kubectl`) are not repeated, and Kubernetes context/namespace switching uses `kubectx` and `kubens` directly, without aliases.

## Vim Configuration (`.vimrc`)

```vim
syntax on              " Habilita o destaque de sintaxe
set number             " Exibe números de linha
set relativenumber     " Exibe números de linha relativos
set showmode           " Exibe o modo atual
set ignorecase         " Busca sem diferenciar maiúsculas/minúsculas
set smartcase          " Busca inteligente de maiúsculas/minúsculas (smartcase)
set autoindent         " Preserva a indentação
set tabstop=2          " Largura do tab
set shiftwidth=2       " Largura da indentação
set expandtab          " Converte tabs em espaços
set bg=dark            " Fundo escuro
```
