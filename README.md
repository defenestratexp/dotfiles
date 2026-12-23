# dotfiles

My bash, zsh, vim and tmux configuration. It's what I run on my workstation,
the Linux boxes in my homelab and my Mac, and most of it leans toward
infrastructure work: Terraform, Ansible, Kubernetes, shell and Python.

## Layout

```
bash/bashrc         entry point: PATH, prompt, loads the modules, then ~/.bashrc.local
bash/bash_*         aliases, functions, git/docker/system/security helpers, language setup
zsh/zshrc           zsh entry point (macOS): Homebrew, history, completion, then the same bash_* modules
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

ln -sf ~/.dotfiles/bash/bashrc ~/.bashrc
ln -sf ~/.dotfiles/vimrc ~/.vimrc
ln -sf ~/.dotfiles/tmux.conf ~/.tmux.conf
git config --global core.excludesfile ~/.dotfiles/gitignore

git clone https://github.com/VundleVim/Vundle.vim.git ~/.vim/bundle/Vundle.vim
vim +PluginInstall +qall
```

`bashrc` finds its modules by following its own symlink. If you keep them
somewhere else, set `DOTFILES_BASH=/path/to/bash` first.

### macOS / zsh

zsh has been the default shell on macOS since Catalina, so on a Mac link
`zshrc` instead of `bashrc`:

```sh
git clone https://github.com/defenestratexp/dotfiles.git ~/.dotfiles

ln -sf ~/.dotfiles/zsh/zshrc ~/.zshrc
ln -sf ~/.dotfiles/vimrc ~/.vimrc
ln -sf ~/.dotfiles/tmux.conf ~/.tmux.conf
git config --global core.excludesfile ~/.dotfiles/gitignore
```

There's only one copy of the aliases and functions. `zshrc` loads the
same `bash/bash_*` modules, in sh emulation, so they behave as they do in bash
while the prompt itself stays ordinary zsh. On top of that it sets up
Homebrew (`brew shellenv`, Apple Silicon or Intel), a 50,000-line shared
history, case-insensitive menu completion, and the same green/blue prompt.
The functions that differ between Linux and macOS (`sysinfo`, `topmem`,
`topcpu`, `health`, `clip`, `ports`, `randstr`) check which one they're on.

Machine-specific settings go in `~/.zshrc.local`, which is loaded last.

## Per-machine settings

The last thing `bashrc` does is source `~/.bashrc.local` if it exists. That
file isn't in the repo, so it's where account ids, registry names, work aliases
and anything else specific to one machine go:

```bash
# ~/.bashrc.local (or ~/.zshrc.local)
export AWS_ACCOUNT_ID=123456789012 AWS_REGION=us-west-2   # used by decrlogin
alias dlab='setdocker deploy@docker-host.example.internal'
```

Because it's loaded last, it can override anything the modules define.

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

- bash 4 or newer, or zsh 5. On macOS use the built-in zsh (`zsh/zshrc`), or
  install a current bash from Homebrew; the system bash 3.2 is too old.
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
