# Zsh with Oh My Zsh. Linked to ~/.zshrc by ./install.sh shell.

# ---------------------------------------------------------------------------
# Oh My Zsh
# ---------------------------------------------------------------------------
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="agnoster"

# Plugins for tools that are not installed skip themselves.
# fzf, kubectl, mise and task also set up their completions and hooks, so
# they need no extra lines below (fzf gives Ctrl+R history search, kubectl
# gives the `k` alias).
plugins=(
    git
    dnf
    fzf
    mise
    task
    kitty
    ansible
    docker
    docker-compose
    helm
    kubectl
    terraform
    nmap
    zsh-ssh      # custom plugin, cloned by ./install.sh shell
    # zsh-syntax-highlighting
    # ssh
)

source "$ZSH/oh-my-zsh.sh"

# agnoster runs `hg` before every prompt whenever Mercurial is installed. Each
# call starts Python and adds ~125 ms of lag per Enter. Git status still shows.
prompt_hg() { }

# ---------------------------------------------------------------------------
# Environment
# ---------------------------------------------------------------------------
export EDITOR=nvim
export PATH="${KREW_ROOT:-$HOME/.krew}/bin:$PATH"   # kubectl plugins

HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt appendhistory

# ---------------------------------------------------------------------------
# Aliases
# ---------------------------------------------------------------------------
# lsd adds icons for files and folders.
if (( $+commands[lsd] )); then
    alias ls='lsd'
    alias lt='ls --tree'
fi
alias l='ls -l'
alias la='ls -a'
alias lla='ls -la'

# ---------------------------------------------------------------------------
# Greeting
# ---------------------------------------------------------------------------
# Pokemon instead of the distro logo: https://gitlab.com/phoneybadger/pokemon-colorscripts
# pokemon-colorscripts --no-title -s -r | fastfetch -c ~/.config/fastfetch/config-pokemon.jsonc \
#     --logo-type file-raw --logo-height 10 --logo-width 5 --logo -
if (( $+commands[fastfetch] )); then
    if [[ -f ~/.config/fastfetch/config-compact.jsonc ]]; then
        fastfetch -c ~/.config/fastfetch/config-compact.jsonc
    else
        fastfetch
    fi
fi
