#!/bin/sh
# install.sh - set up these dotfiles for your shell(s), vim, tmux and git.
#
#   ./install.sh                 your login shell (and the one you ran this from)
#   ./install.sh --shell zsh     a specific shell; repeat for more
#   ./install.sh --all-shells    every supported shell installed here
#   ./install.sh --dry-run       show what would change, change nothing
#   ./install.sh --check         just report shells and tools found
#   ./install.sh --uninstall     take it all back out
#
# Supported shells: bash, zsh, fish, and the POSIX sh family (ash/BusyBox,
# dash, ksh, mksh). Linux and macOS.
#
# What it changes, and how to undo it, is in the README. In short: it adds a
# marked block to your shell's startup file (keeping what's already there),
# symlinks ~/.vimrc and ~/.tmux.conf, and sets git's global excludes file.
# Anything it would overwrite is first copied to <file>.pre-dotfiles. Safe to
# run again: it updates its own blocks and links in place.
#
# Written for POSIX sh so it runs where bash isn't installed (Alpine).

set -u

#############
### SETUP ###
#############

# Where this repo is, following symlinks without readlink -f (not on old macOS)
_self="$0"
while [ -L "$_self" ]; do
    _link="$(readlink "$_self")"
    case "$_link" in /*) _self="$_link" ;; *) _self="$(dirname "$_self")/$_link" ;; esac
done
DOTFILES="$(cd "$(dirname "$_self")" && pwd)"
unset _self _link

OS="$(uname -s)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
# Blocks are named (a file can hold more than one, e.g. ~/.profile for both
# bash and the sh family):  # >>> dotfiles:NAME (managed by ...) >>>
MARK_PREFIX="# >>> dotfiles:"
BACKUP_SUFFIX=".pre-dotfiles"

MODE=install            # install | check | uninstall
DRY_RUN=0
SHELLS=""
ALL_SHELLS=0
DO_VIM=1
DO_VIM_PLUGINS=1
DO_TMUX=1
DO_GIT=1

# Collected for the summary at the end (newline-separated)
DONE=""
SKIPPED=""
NOTES=""

if [ -t 1 ]; then
    C_G="$(printf '\033[0;32m')"; C_Y="$(printf '\033[0;33m')"
    C_B="$(printf '\033[1;34m')"; C_D="$(printf '\033[2m')"; C_N="$(printf '\033[0m')"
else
    C_G=""; C_Y=""; C_B=""; C_D=""; C_N=""
fi

say()     { printf '%s\n' "$*"; }
header()  { printf '\n%s== %s ==%s\n' "$C_B" "$*" "$C_N"; }
ok()      { printf '  %s✓%s %s\n' "$C_G" "$C_N" "$*"; DONE="$DONE$*
"; }
skip()    { printf '  %s–%s %s\n' "$C_Y" "$C_N" "$*"; SKIPPED="$SKIPPED$*
"; }
note()    { printf '  %s!%s %s\n' "$C_Y" "$C_N" "$*"; NOTES="$NOTES$*
"; }
info()    { printf '    %s%s%s\n' "$C_D" "$*" "$C_N"; }
die()     { printf 'install.sh: %s\n' "$*" >&2; exit 1; }

# Run a command, or just print it under --dry-run
run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '    %swould run:%s %s\n' "$C_D" "$C_N" "$*"
    else
        "$@"
    fi
}

have() { command -v "$1" >/dev/null 2>&1; }

usage() {
    sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'
    cat <<'EOF'
Options:
  --shell NAME       configure NAME (bash, zsh, fish, sh, ash, dash, ksh, mksh);
                     repeat or comma-separate for several
  --all-shells       every supported shell installed on this machine
  --no-vim           leave ~/.vimrc alone
  --no-vim-plugins   link ~/.vimrc but don't install Vundle or plugins
  --no-tmux          leave ~/.tmux.conf alone
  --no-git           leave git's global excludes file alone
  --dry-run, -n      print what would change, change nothing
  --check            report shells and tools found, and what would be skipped
  --uninstall        remove everything install.sh added
  -h, --help         this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --shell)         [ $# -ge 2 ] || die "--shell needs a name"
                         SHELLS="$SHELLS $(printf '%s' "$2" | tr ',' ' ')"; shift ;;
        --shell=*)       SHELLS="$SHELLS $(printf '%s' "${1#--shell=}" | tr ',' ' ')" ;;
        --all-shells)    ALL_SHELLS=1 ;;
        --no-vim)        DO_VIM=0 ;;
        --no-vim-plugins) DO_VIM_PLUGINS=0 ;;
        --no-tmux)       DO_TMUX=0 ;;
        --no-git)        DO_GIT=0 ;;
        --dry-run|-n)    DRY_RUN=1 ;;
        --check)         MODE=check ;;
        --uninstall)     MODE=uninstall ;;
        -h|--help)       usage; exit 0 ;;
        *)               usage >&2; die "unknown option: $1" ;;
    esac
    shift
done

[ -f "$DOTFILES/bash/bashrc" ] || die "can't find bash/bashrc next to install.sh ($DOTFILES)"

# Look for tools where they're usually installed, even if this shell's PATH
# doesn't have them yet (a fresh Mac, a non-login shell...).
for _d in /opt/homebrew/bin /opt/homebrew/sbin /usr/local/bin /home/linuxbrew/.linuxbrew/bin \
          "$HOME/.local/bin" "$HOME/bin" "$HOME/.cargo/bin" /usr/local/go/bin "$HOME/go/bin" \
          "$HOME/.rbenv/bin" /snap/bin; do
    [ -d "$_d" ] && case ":$PATH:" in *":$_d:"*) ;; *) PATH="$PATH:$_d" ;; esac
done
export PATH
unset _d

###############
### HELPERS ###
###############

# Is $1 a symlink that points into this repo?
links_here() {
    [ -L "$1" ] || return 1
    case "$(readlink "$1")" in "$DOTFILES"/*) return 0 ;; *) return 1 ;; esac
}

# Copy $1 to $1.pre-dotfiles, once, and only while it's still the user's
# original (no block of ours in it yet)
backup_once() {
    if [ -e "$1" ] && [ ! -e "$1$BACKUP_SUFFIX" ] && ! has_block "$1"; then
        run cp -p "$1" "$1$BACKUP_SUFFIX"
        info "backed up $1 -> $1$BACKUP_SUFFIX"
    fi
}

# Print file $1 without block $2 (no $2: without any of our blocks)
strip_block() {
    awk -v p="$MARK_PREFIX" -v tag="${2:-}" '
        !skip && index($0, p) == 1 {
            t = substr($0, length(p) + 1); sub(/ .*/, "", t)
            if (tag == "" || t == tag) { skip = 1; end = "# <<< dotfiles:" t " <<<"; next }
        }
        skip && $0 == end { skip = 0; next }
        !skip' "$1"
}

has_block() {  # file, [name]
    [ -f "$1" ] && grep -q "^$MARK_PREFIX${2:-}" "$1"
}

# Put block $2 with text $3 into file $1, between markers, replacing an older
# copy of that block. Keeps everything else in the file. Doesn't write
# through symlinks that point outside the repo.
put_block() {
    _file="$1"; _tag="$2"; _body="$3"
    if links_here "$_file"; then
        # Installed the old way (README said: ln -s bash/bashrc ~/.bashrc).
        # Replace the link with a real file that sources the same thing.
        run rm "$_file"
        info "replaced the old symlink $_file with a file that sources it"
    elif [ -L "$_file" ]; then
        skip "$_file is a symlink to $(readlink "$_file"), managed elsewhere; add this yourself:"
        printf '%s\n' "$_body" | sed 's/^/        /'
        return 1
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        if has_block "$_file" "$_tag"; then
            info "would update the dotfiles:$_tag block in $_file"
        else
            info "would add a dotfiles block to $_file:"
            printf '%s\n' "$_body" | sed 's/^/        /'
        fi
        return 0
    fi
    _tmp="$(mktemp "${TMPDIR:-/tmp}/dotfiles.XXXXXX")" || die "mktemp failed"
    if [ -f "$_file" ]; then
        backup_once "$_file"
        strip_block "$_file" "$_tag" > "$_tmp"
        # one blank line between the user's content and our block
        [ -s "$_tmp" ] && [ -n "$(tail -c 1 "$_tmp")" ] && echo >> "$_tmp"
    fi
    {
        printf '%s%s (managed by %s/install.sh) >>>\n' "$MARK_PREFIX" "$_tag" "$DOTFILES"
        printf '%s\n' "$_body"
        printf '# <<< dotfiles:%s <<<\n' "$_tag"
    } >> "$_tmp"
    # cat > keeps the file's owner and permissions (and works the same on BSD and GNU)
    mkdir -p "$(dirname "$_file")" && cat "$_tmp" > "$_file"
    rm -f "$_tmp"
}

remove_block() {
    has_block "$1" || return 0
    if [ "$DRY_RUN" -eq 1 ]; then info "would remove the dotfiles block from $1"; return 0; fi
    _tmp="$(mktemp "${TMPDIR:-/tmp}/dotfiles.XXXXXX")" || die "mktemp failed"
    strip_block "$1" > "$_tmp" && cat "$_tmp" > "$1"
    # nothing left but what we created? then the file was ours: remove it
    if ! grep -q '[^[:space:]]' "$1" 2>/dev/null && [ ! -e "$1$BACKUP_SUFFIX" ]; then
        rm -f "$1"
    fi
    rm -f "$_tmp"
    ok "removed the dotfiles block from $1"
}

# Symlink $1 (in the repo) to $2, backing up whatever real file was there
link_file() {
    _src="$1"; _dst="$2"
    if links_here "$_dst" && [ "$(readlink "$_dst")" = "$_src" ]; then
        info "$_dst already links to $_src"
        return 0
    fi
    if [ -e "$_dst" ] || [ -L "$_dst" ]; then
        if [ -L "$_dst" ]; then
            info "$_dst was a symlink to $(readlink "$_dst"); replacing it"
            [ -e "$_dst$BACKUP_SUFFIX" ] || run cp -P "$_dst" "$_dst$BACKUP_SUFFIX"
        else
            backup_once "$_dst"
        fi
        run rm -f "$_dst"
    fi
    run mkdir -p "$(dirname "$_dst")"
    run ln -s "$_src" "$_dst"
}

unlink_file() {
    links_here "$1" || return 0
    run rm -f "$1"
    if [ -e "$1$BACKUP_SUFFIX" ] || [ -L "$1$BACKUP_SUFFIX" ]; then
        run mv "$1$BACKUP_SUFFIX" "$1"
        ok "removed link $1 and restored your previous file"
    else
        ok "removed link $1"
    fi
}

# Version as a sortable number: 3.2.57 -> 3002057
vnum() { printf '%s' "$1" | awk -F. '{ printf "%d", $1*1000000 + $2*1000 + $3 }'; }

######################
### SHELL DETECTION ##
######################

# The account's login shell: what a new terminal window opens
login_shell() {
    _ls=""
    case "$OS" in
        Darwin) _ls="$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}')" ;;
        *)      have getent && _ls="$(getent passwd "$(id -un)" | cut -d: -f7)" ;;
    esac
    [ -n "$_ls" ] || _ls="${SHELL:-}"
    printf '%s' "$_ls"
}

# The interactive shell this script was started from
parent_shell() {
    ps -p "$PPID" -o comm= 2>/dev/null | sed 's/^-//; s/^.*\///'
}

# Map a shell path or name to one we support (or "unsupported:<name>")
classify() {
    _n="$(basename "${1:-}" 2>/dev/null)"; _n="${_n#-}"
    case "$_n" in
        bash|zsh|fish|dash|ksh|mksh|ash) printf '%s' "$_n" ;;
        ksh93|pdksh|oksh|lksh) printf 'ksh' ;;
        busybox) printf 'ash' ;;
        sh)
            # what /bin/sh really is
            _real="$(ls -l "$(command -v sh)" 2>/dev/null | sed 's/.*-> //')"
            case "$_real" in
                *busybox*) printf 'ash' ;; *dash*) printf 'dash' ;;
                *bash*) printf 'bash' ;; *) printf 'sh' ;;
            esac ;;
        "") printf '' ;;
        *) printf 'unsupported:%s' "$_n" ;;
    esac
}

# Settle which shells to configure
choose_shells() {
    if [ "$ALL_SHELLS" -eq 1 ]; then
        for _s in bash zsh fish dash ksh mksh; do have "$_s" && SHELLS="$SHELLS $_s"; done
        [ "$(classify sh)" = ash ] && SHELLS="$SHELLS ash"
    fi
    if [ -z "$(printf '%s' "$SHELLS" | tr -d ' ')" ]; then
        _login="$(classify "$(login_shell)")"
        _parent="$(classify "$(parent_shell)")"
        if [ -n "$_parent" ] && [ "$_parent" != "$_login" ]; then
            say "Your login shell is ${_login:-unknown}; you ran this from $_parent. Configuring both."
        else
            say "Your login shell is ${_login:-unknown}."
        fi
        SHELLS="$_login $_parent"
    fi
    _out=""
    for _s in $SHELLS; do
        case "$_s" in
            unsupported:*)
                note "${_s#unsupported:} isn't supported (bash, zsh, fish and the sh family are). Use --shell to pick one." ;;
            sh) _out="$_out sh" ;;
            bash|zsh|fish|ash|dash|ksh|mksh) _out="$_out $_s" ;;
            *) note "unknown shell '$_s'; skipping" ;;
        esac
    done
    # One entry each. ash/dash/ksh/mksh/sh share one setup (~/.shrc), so
    # they collapse to a single "sh:<first one named>".
    SHELLS="$(printf '%s\n' $_out | awk '
        /^(ash|dash|ksh|mksh|sh)$/ { if (!fam++) print "sh:" $0; next }
        NF && !seen[$0]++' | tr '\n' ' ')"
}

#########################
### PER-SHELL INSTALL ###
#########################

install_bash() {
    header "bash"
    have bash || { skip "bash isn't installed; not configuring it"; return; }
    _bv="$(bash -c 'echo "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')"
    _bpath="$(command -v bash)"
    if [ "$(vnum "$_bv")" -lt "$(vnum 4.0)" ]; then
        note "bash $_bv at $_bpath is older than 4.0 (macOS ships 3.2). It works, but install a current one: brew install bash"
        [ "$OS" = Darwin ] && info "then: sudo sh -c 'echo $(brew --prefix 2>/dev/null || echo /opt/homebrew)/bin/bash >> /etc/shells' && chsh -s \$(brew --prefix)/bin/bash"
    fi

    put_block "$HOME/.bashrc" bash "export DOTFILES_BASH=\"$DOTFILES/bash\"
[ -f \"\$DOTFILES_BASH/bashrc\" ] && . \"\$DOTFILES_BASH/bashrc\"" && ok "~/.bashrc loads $DOTFILES/bash/bashrc"

    # Login shells (every macOS Terminal window, ssh sessions) read
    # ~/.bash_profile, or ~/.bash_login, or ~/.profile -- the first that
    # exists -- and NOT ~/.bashrc. Make sure that file pulls in ~/.bashrc.
    _login_file=""
    for _f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
        [ -e "$_f" ] && { _login_file="$_f"; break; }
    done
    if [ -n "$_login_file" ] && strip_block "$_login_file" | grep -q 'bashrc'; then
        info "$_login_file already loads ~/.bashrc"
    elif [ "$_login_file" = "$HOME/.profile" ] && [ "$OS" != Darwin ]; then
        # Debian/Ubuntu-style ~/.profile that doesn't load bashrc: add it there
        put_block "$HOME/.profile" bash-login '[ -n "$BASH_VERSION" ] && [ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"' \
            && ok "~/.profile loads ~/.bashrc for bash login shells"
    else
        _target="${_login_file:-$HOME/.bash_profile}"
        [ "$_target" = "$HOME/.profile" ] && _target="$HOME/.bash_profile"
        # A new ~/.bash_profile hides ~/.profile from bash, so load that too.
        put_block "$_target" bash-login '[ -f "$HOME/.profile" ] && . "$HOME/.profile"
[ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"' && ok "$(echo "$_target" | sed "s|$HOME|~|") loads ~/.bashrc for login shells"
    fi
    info "your own settings: ~/.bashrc.local (loaded last, not in the repo)"
}

install_zsh() {
    header "zsh"
    have zsh || { skip "zsh isn't installed; not configuring it"; return; }
    _zv="$(zsh -c 'echo $ZSH_VERSION')"
    [ "$(vnum "$_zv")" -lt "$(vnum 5.1)" ] && note "zsh $_zv is old; 5.1 or newer is expected"
    _zdir="${ZDOTDIR:-$HOME}"
    put_block "$_zdir/.zshrc" zsh "export DOTFILES_BASH=\"$DOTFILES/bash\"
[ -f \"$DOTFILES/zsh/zshrc\" ] && source \"$DOTFILES/zsh/zshrc\"" && ok "$_zdir/.zshrc loads $DOTFILES/zsh/zshrc"
    if [ -d "${ZSH:-$HOME/.oh-my-zsh}" ] || grep -qs 'oh-my-zsh\|prezto\|zinit\|antigen' "$_zdir/.zshrc"; then
        note "zsh framework found (oh-my-zsh or similar). Our block loads after it, so our prompt and history settings win; set PROMPT again in ~/.zshrc.local to keep your theme"
    fi
    info "your own settings: ~/.zshrc.local (loaded last, not in the repo)"
}

install_fish() {
    header "fish"
    have fish || { skip "fish isn't installed; not configuring it"; return; }
    _fv="$(fish --version 2>/dev/null | awk '{print $NF}')"
    if [ "$(vnum "$_fv")" -lt "$(vnum 3.2)" ]; then
        skip "fish $_fv is older than 3.2 (needs fish_add_path); not configuring it"
        return
    fi
    link_file "$DOTFILES/fish/dotfiles.fish" "$CONFIG_HOME/fish/conf.d/dotfiles.fish" \
        && ok "$CONFIG_HOME/fish/conf.d/dotfiles.fish -> repo (your config.fish is untouched)"
    info "fish gets a native port of the everyday aliases and functions, not every bash helper"
    info "your own settings: ~/.config/fish/local.fish or config.fish"
    have nvm || [ -s "${NVM_DIR:-$HOME/.nvm}/nvm.sh" ] && note "nvm is a bash/zsh tool; in fish use the nvm.fish plugin"
}

install_sh() {
    _which="$1"
    header "$_which (POSIX sh family)"
    have "$_which" || [ "$_which" = ash ] || { skip "$_which isn't installed; not configuring it"; return; }
    link_file "$DOTFILES/sh/shrc" "$HOME/.shrc" && ok "~/.shrc -> $DOTFILES/sh/shrc"
    # ash, dash, ksh and mksh read $ENV when they start interactively; login
    # shells read ~/.profile, which is where ENV gets set.
    put_block "$HOME/.profile" sh "DOTFILES_BASH=\"$DOTFILES/bash\"; export DOTFILES_BASH
ENV=\"\$HOME/.shrc\"; export ENV" && ok "~/.profile sets ENV=~/.shrc"
    info "takes effect in new login shells (or: . ~/.profile)"
    info "bash/zsh-only parts are left out here: k8s-exam, rbenv, virtualenvwrapper, nvm"
    info "your own settings: ~/.shrc.local"
}

#######################
### VIM, TMUX, GIT ###
#######################

install_vim() {
    header "vim"
    [ "$DO_VIM" -eq 1 ] || { skip "vim: skipped (--no-vim)"; return; }
    if ! have vim; then
        if have nvim; then
            skip "vim isn't installed (neovim is); vimrc is for vim, so not configuring it"
        else
            skip "vim isn't installed; not configuring it"
        fi
        return
    fi
    _vv="$(vim --version 2>/dev/null | awk 'NR==1 {print $5}')"
    [ "$(vnum "$_vv")" -lt "$(vnum 8.0)" ] && note "vim $_vv is older than 8.0; some plugins may not load"
    link_file "$DOTFILES/vimrc" "$HOME/.vimrc" && ok "~/.vimrc -> repo"

    [ "$DO_VIM_PLUGINS" -eq 1 ] || { skip "vim plugins: skipped (--no-vim-plugins)"; return; }
    if ! have git; then
        skip "git isn't installed, so Vundle and the vim plugins can't be fetched"
        return
    fi
    if [ -d "$HOME/.vim/bundle/Vundle.vim" ]; then
        info "Vundle already installed"
    else
        run git clone -q https://github.com/VundleVim/Vundle.vim.git "$HOME/.vim/bundle/Vundle.vim" \
            || { note "couldn't clone Vundle (offline?); run install.sh again later"; return; }
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        info "would run: vim +PluginInstall +qall (installs the Vundle plugins)"
    else
        info "installing vim plugins (PluginInstall, needs network)..."
        if vim -E -s -u "$HOME/.vimrc" +PluginInstall +qall </dev/null >/dev/null 2>&1; then
            ok "vim plugins installed"
        else
            note "PluginInstall reported errors; open vim and run :PluginInstall to see them"
        fi
    fi
    # Syntastic runs these linters when they're on PATH (vimrc lists them)
    _missing=""
    for _t in pylint shellcheck yamllint terraform puppet-lint tidy stylelint jslint; do
        have "$_t" || _missing="$_missing $_t"
    done
    [ -n "$_missing" ] && info "Syntastic checks a file type only when its linter is installed; not found:$_missing"
}

install_tmux() {
    header "tmux"
    [ "$DO_TMUX" -eq 1 ] || { skip "tmux: skipped (--no-tmux)"; return; }
    have tmux || { skip "tmux isn't installed; not configuring it"; return; }
    _tv="$(tmux -V | awk '{print $2}' | tr -dc '0-9.')"
    [ "$(vnum "$_tv")" -lt "$(vnum 2.9)" ] && note "tmux $_tv is older than 2.9; some settings in tmux.conf may be rejected"
    if [ -f "$CONFIG_HOME/tmux/tmux.conf" ] && [ ! -e "$HOME/.tmux.conf" ]; then
        note "you have $CONFIG_HOME/tmux/tmux.conf; ~/.tmux.conf takes precedence over it once linked"
    fi
    link_file "$DOTFILES/tmux.conf" "$HOME/.tmux.conf" && ok "~/.tmux.conf -> repo"
    have tmuxifier || info "tmuxprofile/devops.session.sh needs tmuxifier (not installed; the profiles are optional)"
}

install_git() {
    header "git"
    [ "$DO_GIT" -eq 1 ] || { skip "git: skipped (--no-git)"; return; }
    have git || { skip "git isn't installed; not setting a global excludes file"; return; }
    _cur="$(git config --global --get core.excludesfile 2>/dev/null || true)"
    if [ "$_cur" = "$DOTFILES/gitignore" ]; then
        info "core.excludesfile already points here"
    elif [ -n "$_cur" ]; then
        skip "git core.excludesfile is already $_cur; leaving it (merge $DOTFILES/gitignore into it if you like)"
        return
    else
        run git config --global core.excludesfile "$DOTFILES/gitignore"
    fi
    ok "git global excludes file: $DOTFILES/gitignore"
}

##########################
### TOOLS AND LANGUAGES ###
##########################

# Python on macOS: /usr/bin/python3 can be the stub that only offers to
# install the Command Line Tools. Treat that as "not installed".
real_python3() {
    have python3 || return 1
    if [ "$OS" = Darwin ] && [ "$(command -v python3)" = /usr/bin/python3 ]; then
        xcode-select -p >/dev/null 2>&1 || return 1
    fi
    return 0
}

# One line per tool: found (and so configured) or missing (and so skipped).
# The modules check again every time a shell starts, so installing a tool
# later turns its part on without re-running this script.
report_tools() {
    header "languages and tools"
    _row() { # name, found(0/1), what it enables, install hint
        if [ "$2" -eq 1 ]; then
            printf '  %s✓%s %-17s %s\n' "$C_G" "$C_N" "$1" "$3"
        else
            printf '  %s–%s %-17s %s\n' "$C_Y" "$C_N" "$1" "not found: $3 is skipped${4:+ ($4)}"
            SKIPPED="$SKIPPED$1 not installed: $3 skipped
"
        fi
    }
    _yes() { "$@" >/dev/null 2>&1 && echo 1 || echo 0; }
    _brew_or() { [ "$OS" = Darwin ] && echo "brew install $1" || echo "$2"; }

    say "  Languages"
    _row ruby/rbenv      "$(_yes have rbenv)"   "rbenv shims and init" "$(_brew_or rbenv 'github.com/rbenv/rbenv')"
    _row python3         "$(_yes real_python3)" "Python tooling" "$(_brew_or python 'your package manager')"
    _row virtualenvwrapper "$(_yes have virtualenvwrapper.sh)" "workon/mkvirtualenv" "pip install --user virtualenvwrapper"
    _row go              "$(_yes have go)"      "GOPATH and GOBIN on PATH" "$(_brew_or go 'go.dev/dl')"
    _row rust/cargo      "$([ -f "$HOME/.cargo/env" ] && echo 1 || echo 0)" "cargo env" "rustup.rs"
    _row node/nvm        "$([ -s "${NVM_DIR:-$HOME/.nvm}/nvm.sh" ] && echo 1 || echo 0)" "nvm and its completion" "github.com/nvm-sh/nvm"

    say "  Tools"
    _row git             "$(_yes have git)"     "git shortcuts (gs, gl, gac...)" ""
    _row docker          "$(_yes have docker)"  "docker helpers and setdocker, molecule" ""
    _row kubectl         "$(_yes have kubectl)" "k8s-exam" ""
    _row terraform       "$(_yes have terraform)" "terraform completion" ""
    _row direnv          "$(_yes have direnv)"  "direnv hook" ""
    _row aws             "$(_yes have aws)"     "decrlogin (ECR login)" ""
    _row tmux            "$(_yes have tmux)"    "tmux.conf" ""
    _row vim             "$(_yes have vim)"     "vimrc" ""
    _row jq              "$(_yes have jq)"      "pretty dinspect output" ""
    _row pwgen           "$(_yes have pwgen)"   "genpass/gimmeapass (genpass falls back to openssl)" ""
    _row openssl         "$(_yes have openssl)" "gensha/genhash fallbacks" ""
    if [ "$OS" = Darwin ]; then
        _row pbcopy      "$(_yes have pbcopy)"  "clip" ""
    else
        _row "xclip/wl-copy" "$( { have xclip || have wl-copy || have xsel; } && echo 1 || echo 0)" "clip" "xclip, or wl-clipboard on Wayland"
    fi
    _row 7z              "$(_yes have 7z)"      "extract for .7z/.iso/.dmg" ""
    _row keychain        "$(_yes have keychain)" "keychain via ~/.mykeychain" ""
    _row alacritty       "$(_yes have alacritty)" "alacritty completion" ""
    unset -f _row _yes _brew_or 2>/dev/null || true
}

#################
### UNINSTALL ###
#################

do_uninstall() {
    header "uninstall"
    for _f in "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile" "${ZDOTDIR:-$HOME}/.zshrc"; do
        remove_block "$_f"
    done
    for _f in "$HOME/.vimrc" "$HOME/.tmux.conf" "$HOME/.shrc" "$CONFIG_HOME/fish/conf.d/dotfiles.fish"; do
        unlink_file "$_f"
    done
    if have git && [ "$(git config --global --get core.excludesfile 2>/dev/null)" = "$DOTFILES/gitignore" ]; then
        run git config --global --unset core.excludesfile
        ok "unset git core.excludesfile"
    fi
    say ""
    say "Left in place: ~/.vim/bundle (Vundle and plugins), *.local files, and the"
    say "*$BACKUP_SUFFIX backups of your original files. Open a new terminal to finish."
}

############
### MAIN ###
############

say "${C_B}dotfiles${C_N} from $DOTFILES on $OS$( [ "$DRY_RUN" -eq 1 ] && echo ' (dry run: nothing will change)')"

case "$MODE" in
    uninstall) do_uninstall; exit 0 ;;
esac

choose_shells
say "Shells to configure: $(printf '%s' "$SHELLS" | sed 's/sh://g; s/^ *//')"

if [ "$MODE" = check ]; then
    report_tools
    exit 0
fi

for _s in $SHELLS; do
    case "$_s" in
        bash) install_bash ;;
        zsh)  install_zsh ;;
        fish) install_fish ;;
        sh:*) install_sh "${_s#sh:}" ;;
        sh)   install_sh sh ;;
    esac
done
install_vim
install_tmux
install_git
report_tools

header "summary"
if [ "$DRY_RUN" -eq 1 ]; then
    say "  Dry run: nothing was changed. Run without --dry-run to apply."
else
    say "  Done. Open a new terminal (or reload) to start using it."
fi
if [ -n "$NOTES" ]; then
    say "  Worth a look:"
    printf '%s' "$NOTES" | sed 's/^/    - /'
fi
say "  Anything not installed was skipped; install it later and it switches on by"
say "  itself in new shells. Undo everything with: $DOTFILES/install.sh --uninstall"
