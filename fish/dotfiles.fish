# dotfiles.fish - fish version of these dotfiles
#
# fish can't read the bash_* modules (different syntax), so this is a native
# port of the parts used every day: PATH, prompt, aliases, git/docker
# shortcuts and the most-used helpers. install.sh links it into
# ~/.config/fish/conf.d/, so your own config.fish is left alone and still
# loads after it.

status is-interactive; or return

#################
### CORE PATH ###
#################

# macOS: fish already starts from /etc/paths and /etc/paths.d.
# Homebrew: /opt/homebrew (Apple Silicon), /usr/local (Intel), linuxbrew.
for brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew
    if test -x $brew
        $brew shellenv fish | source
        break
    end
end
set -e brew

# fish_add_path skips missing dirs and never adds a duplicate
fish_add_path --global --append $HOME/bin
fish_add_path --global --move $HOME/.local/bin   # user-installed tools win

##############
### PROMPT ###
##############

set -g fish_greeting ''

function fish_prompt
    set_color green; printf '[%s@%s] ' $USER (prompt_hostname)
    set_color blue; printf 'DIR: %s' (basename (prompt_pwd))
    set_color normal; printf ' $: '
end

###############
### ALIASES ###
###############

alias ll 'ls -alF'
alias la 'ls -A'
alias l 'ls -CF'
alias df 'df -h'
alias c clear
alias q exit
alias back 'cd -'
alias hg 'history | grep'
alias psg 'ps aux | grep -v grep | grep -i'
alias path 'string split : $PATH'
alias timestamp 'date +%Y%m%d_%H%M%S'
alias reload 'exec fish'
alias myip 'curl -s https://ipinfo.io/ip; or curl -s http://ipecho.net/plain'
alias pingg 'ping -c 3 google.com'

#################
### FUNCTIONS ###
#################

# ssh that renames the tmux window to the host first
function conn --wraps ssh
    if set -q TMUX
        tmux rename-window "SERVER:$argv"
    end
    command ssh $argv
end

function mcd --description 'mkdir -p and cd into it'
    mkdir -p $argv[1]; and cd $argv[1]
end

function bak --description 'copy a file to file.bak.<timestamp>'
    test -f "$argv[1]"; or begin; echo "Usage: bak <file>"; return 1; end
    cp $argv[1] $argv[1].bak.(date +%Y%m%d_%H%M%S); and echo "Backed up: $argv[1]"
end

function ff --description 'find files by name'
    find (test -n "$argv[2]"; and echo $argv[2]; or echo .) -type f -iname "*$argv[1]*" 2>/dev/null
end

function dsize --description 'sizes of the entries in a directory, sorted'
    du -sh (test -n "$argv[1]"; and echo $argv[1]; or echo .)/* 2>/dev/null | sort -h
end

function crawl --description 'recursive grep'
    grep -R $argv[1] (test -n "$argv[2]"; and echo $argv[2]; or echo .)
end

function extract --description 'unpack most archive types'
    for f in $argv
        switch $f
            case '*.tar.bz2' '*.tar.gz' '*.tar.xz' '*.tbz2' '*.tgz' '*.txz' '*.tar'
                tar xvf $f
            case '*.bz2'; bunzip2 $f
            case '*.gz'; gunzip $f
            case '*.zip'; unzip $f
            case '*.rar'; unrar x -ad $f
            case '*.xz'; unxz $f
            case '*.7z' '*.iso' '*.dmg' '*.rpm' '*.deb'; 7z x $f
            case '*'; echo "extract: don't know how to unpack $f" >&2; return 1
        end
    end
end

function clip --description 'copy text to the clipboard'
    if type -q pbcopy
        echo -n "$argv" | pbcopy
    else if type -q wl-copy
        echo -n "$argv" | wl-copy
    else if type -q xclip
        echo -n "$argv" | xclip -sel clipboard
    else
        echo "clip: no pbcopy, wl-copy or xclip" >&2; return 1
    end
end

function genpass --description 'random password (default 20 chars)'
    set -l n (test -n "$argv[1]"; and echo $argv[1]; or echo 20)
    if type -q pwgen
        pwgen -sy $n 1
    else
        openssl rand -base64 48 | tr -d '\n' | head -c $n; echo
    end
end

function randstr --description 'random alphanumeric string'
    set -l n (test -n "$argv[1]"; and echo $argv[1]; or echo 32)
    LC_ALL=C tr -dc 'a-zA-Z0-9' </dev/urandom | head -c $n; echo
end

function weather
    curl -s "wttr.in/$argv[1]?format=3"
end

##############
### DOCKER ###
##############

if type -q docker
    # setdocker user@host | ssh://user@host | local
    function setdocker --description 'point docker at a remote engine, or local'
        switch "$argv[1]"
            case '' local
                set -e DOCKER_HOST; echo "Docker host: local"
            case '*://*'
                set -gx DOCKER_HOST $argv[1]; echo "Docker host: $DOCKER_HOST"
            case '*'
                set -gx DOCKER_HOST ssh://$argv[1]; echo "Docker host: $DOCKER_HOST"
        end
    end
    alias dps 'docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"'
    alias dpsa 'docker ps -a --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"'
    alias dimages 'docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedSince}}"'
    alias dstats 'docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}"'
    alias dc 'docker compose'
    alias dcu 'docker compose up -d'
    alias dcd 'docker compose down'
    alias dcl 'docker compose logs -f'
    alias dcr 'docker compose restart'
    function dlogs; docker logs -f --tail (test -n "$argv[2]"; and echo $argv[2]; or echo 100) $argv[1]; end
    function dexec; docker exec -it $argv[1] /bin/bash 2>/dev/null; or docker exec -it $argv[1] /bin/sh; end
end

###########
### GIT ###
###########

if type -q git
    alias gs 'git status'
    alias gd 'git diff'
    alias gds 'git diff --staged'
    alias gco 'git checkout'
    alias gb 'git branch'
    alias gba 'git branch -a'
    alias gp 'git pull'
    alias gph 'git push'
    alias gf 'git fetch --all --prune'
    alias gnb 'git checkout -b'
    alias gamend 'git commit --amend --no-edit'
    alias gcurrent 'git rev-parse --abbrev-ref HEAD'
    alias glast 'git diff-tree --no-commit-id --name-only -r HEAD'
    alias ga 'git add'
    alias gaa 'git add -A'
    alias gci 'git commit'
    function gl; git log --oneline -n (test -n "$argv[1]"; and echo $argv[1]; or echo 20); end
    function glog
        git log --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit -n (test -n "$argv[1]"; and echo $argv[1]; or echo 20)
    end
    function gcm; git commit -m "$argv"; end
    function gac; git add -A; and git commit -m "$argv"; end
    function gacp; git add -A; and git commit -m "$argv"; and git push; end
end

##################
### KUBERNETES ###
##################

if type -q kubectl
    # Exam-style shell for the CKA/CKAD: k=kubectl, $do and $now
    function k8s-exam
        alias k kubectl
        kubectl completion fish | source
        complete -c k -w kubectl
        set -gx do '--dry-run=client' '-o' 'yaml'
        set -gx now '--force' '--grace-period=0'
        echo "exam mode: k=kubectl, \$do, \$now  (k8s-exam-off to undo)"
    end
    function k8s-exam-off
        functions -e k
        set -e do now
        echo "exam mode off"
    end
end

#################
### LANGUAGES ###
#################

type -q rbenv; and rbenv init - fish | source

if test -d /usr/local/go; or type -q go
    set -gx GOPATH (set -q GOPATH; and echo $GOPATH; or echo $HOME/go)
    set -gx GOBIN $GOPATH/bin
    fish_add_path --global --append /usr/local/go/bin $GOBIN
end

test -f $HOME/.cargo/env.fish; and source $HOME/.cargo/env.fish

# nvm and virtualenvwrapper are bash/zsh tools. fish users want the nvm.fish
# plugin and virtualfish instead; nothing to set up here.

type -q direnv; and direnv hook fish | source

#####################
### MACHINE-LOCAL ###
#####################

test -f $HOME/.config/fish/local.fish; and source $HOME/.config/fish/local.fish
