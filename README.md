# dotfiles

My bash, zsh, vim and tmux configuration. It's what I run on my workstation,
the Linux boxes in my homelab and my Mac, and most of it leans toward
infrastructure work: Terraform, Ansible, Kubernetes, shell and Python.

## Layout

```
install.sh          sets it all up for your shell(s); see below
bash/bashrc         bash entry point: PATH, prompt, loads the modules, then ~/.bashrc.local
bash/bash_*         aliases, functions, git/docker/system/security helpers, language setup
                    (plain POSIX sh, shared by bash, zsh and the sh family)
zsh/zshrc           zsh entry point (the macOS default): Homebrew, history, completion, then bash_*
sh/shrc             ash (BusyBox/Alpine), dash, ksh and mksh: PATH, prompt, then bash_*
fish/dotfiles.fish  fish: a native port of the everyday aliases and functions
vimrc               Vundle plugins, per-language indentation, Syntastic linters
tmux.conf           small single-file tmux config
tmuxprofile/        a few tmux session layouts
gitignore           global gitignore
```

![Where each file lands, and the order bashrc loads the modules](docs/diagrams/layout.png)

*Where each file lands, and the order `bashrc` loads the modules.*

## Install

```sh
git clone https://github.com/defenestratexp/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./install.sh --dry-run    # see what it would change
./install.sh
```

Then open a new terminal. Read `install.sh` first if you like; it's plain sh
and commented. It runs on Linux and macOS, and doesn't need bash (so it works
on Alpine).

**Which shell.** By default it sets up your login shell (the one a new
terminal opens) and the shell you ran it from, if that's different. On macOS
the login shell is read with `dscl`, elsewhere from `getent passwd`. Choose
yourself with `--shell zsh` (repeatable, or `--shell bash,fish`), or
`--all-shells` for every supported shell that's installed.

| Shell | What it gets | Where |
|---|---|---|
| bash | everything | a block in `~/.bashrc`, and your login file (`~/.bash_profile` on macOS) loads `~/.bashrc` |
| zsh | everything | a block in `${ZDOTDIR:-~}/.zshrc` |
| fish (3.2+) | PATH, prompt, aliases, git/docker/kubectl helpers | a link in `~/.config/fish/conf.d/`; your `config.fish` is untouched |
| ash, dash, ksh, mksh | everything except the bash/zsh-only parts (`k8s-exam`, rbenv, virtualenvwrapper, nvm) | `~/.shrc`, with `ENV=~/.shrc` set in `~/.profile` |

csh/tcsh, nushell, xonsh and PowerShell aren't supported; the script says so
and changes nothing for them.

**How it changes your files.** Startup files get a marked block, and
everything else in them stays put:

```sh
# >>> dotfiles:bash (managed by /home/you/.dotfiles/install.sh) >>>
export DOTFILES_BASH="/home/you/.dotfiles/bash"
[ -f "$DOTFILES_BASH/bashrc" ] && . "$DOTFILES_BASH/bashrc"
# <<< dotfiles:bash <<<
```

It doesn't replace `~/.bashrc` with a symlink, because installers like
rustup, conda and nvm append to that file, and through a symlink their lines
would end up in this repo. `~/.vimrc`, `~/.tmux.conf` and the fish file are
symlinks, since nothing else writes to them. Anything it would overwrite is
copied to `<file>.pre-dotfiles` first. Running it again updates the blocks
and links in place. If you installed the old way, with `~/.bashrc` linked to
`bash/bashrc`, it swaps the link for a block.

**What's installed, and what isn't.** It checks for each language and tool
the config knows about and prints what it found:

```
  Languages
  ✓ python3           Python tooling
  – go                not found: GOPATH and GOBIN on PATH is skipped (brew install go)
  – node/nvm          not found: nvm and its completion is skipped (github.com/nvm-sh/nvm)
  Tools
  ✓ git               git shortcuts (gs, gl, gac...)
  – kubectl           not found: k8s-exam is skipped
```

Nothing is installed for you. The modules check again each time a shell
starts, so installing Go or kubectl later switches that part on without
re-running the script. `./install.sh --check` prints just this report. It
also skips vim, tmux or git setup when the program isn't there (and with
`--no-vim`, `--no-vim-plugins`, `--no-tmux`, `--no-git`).

**macOS specifics.**

- PATH starts from `path_helper` (`/etc/paths`, `/etc/paths.d`), so
  installers that register themselves there keep working, then Homebrew:
  `/opt/homebrew` on Apple Silicon, `/usr/local` on Intel.
- Terminal opens login shells, and bash login shells read `~/.bash_profile`
  rather than `~/.bashrc`, so the installer makes sure that file loads
  `~/.bashrc` (and `~/.profile`, which a new `~/.bash_profile` would hide).
- The system bash is 3.2. It's flagged, with how to install a current one;
  zsh is the easier choice on a Mac.
- `/usr/bin/python3` without the Command Line Tools is only a stub that offers
  to install them, so it counts as not installed.

**Undo.** `./install.sh --uninstall` removes the blocks and links, restores
any file a link replaced, and unsets git's excludes file if it points here.
It leaves `~/.vim/bundle`, your `*.local` files and the `*.pre-dotfiles`
backups.

### By hand

If you'd rather not run the script, source the entry point for your shell
from its startup file, e.g. in `~/.zshrc`:

```sh
source ~/.dotfiles/zsh/zshrc
```

(`bash/bashrc` from `~/.bashrc`; `sh/shrc` via `ENV` for the sh family;
link `fish/dotfiles.fish` into `~/.config/fish/conf.d/`.) The modules are
found relative to the entry point, or set `DOTFILES_BASH=/path/to/bash`.

## Per-machine settings

The last thing each entry point does is load a local file if it exists:
`~/.bashrc.local`, `~/.zshrc.local`, `~/.shrc.local` or
`~/.config/fish/local.fish`. None of them is in the repo, so that's where account ids, registry names, work aliases
and anything else specific to one machine go:

```bash
# ~/.bashrc.local (or ~/.zshrc.local)
export AWS_ACCOUNT_ID=123456789012 AWS_REGION=us-west-2   # used by decrlogin
alias dlab='setdocker deploy@docker-host.example.internal'
```

Because it's loaded last, it can override anything the modules define.

If you keep a private fork of this repo, put settings every one of your
machines should share in `bash/bash_site` instead. `bashrc` and `zshrc` load it
after the other modules when it exists (this repo doesn't have one).

## A few things I use daily

- `conn host` is plain ssh that renames the tmux window to the host first.
- `setdocker user@host` points the docker CLI at a remote engine over SSH;
  `setdocker` on its own switches back to local.
- `decrlogin [region] [account]` logs docker in to ECR, falling back to
  `AWS_REGION` and `AWS_ACCOUNT_ID`.
- `k8s-exam` sets up a shell like the CKA/CKAD exam terminal (`k=kubectl`
  with completion, `$do` for `--dry-run=client -o yaml`, `$now` for a forced
  delete); `k8s-exam-off` undoes it.
- In vim, `C-n` toggles NERDTree and Terraform files are formatted on save.
  Python and Terraform indent 4 spaces; JS, HTML, CSS, shell and Ruby indent 2.

## Requirements

- One of: bash 4+, zsh 5.1+, fish 3.2+, or a POSIX sh (ash, dash, ksh, mksh).
  On macOS the built-in zsh is the easy choice; the system bash 3.2 works but
  is old (`brew install bash` for a current one).
- vim 8+ with Vundle, and a 256-color terminal for the color scheme.
- Optional, used by individual functions: `jq`, `pwgen`, `xclip`/`xsel` or
  `pbcopy`, `openssl`, the `aws` CLI, `docker`, `direnv`, `rbenv`,
  `virtualenvwrapper`, `nvm`, and `tmuxifier` for `tmuxprofile/devops.session.sh`.

## Credits

My bigger tmux setup is built on Alexey Samoshkin's
[tmux-config](https://github.com/samoshkin/tmux-config), which isn't included
here; get it from that repository. The vim color scheme is xoria256 by
Dmitriy Y. Zotikov, installed as a Vundle plugin.

## License

MIT for the files in this repository. See [LICENSE](LICENSE).
