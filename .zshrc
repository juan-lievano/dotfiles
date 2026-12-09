# Vi keybindings
bindkey -v

# ...but not vi's delete-word / delete-line. `bindkey -v` puts ^W on
# vi-backward-kill-word and ^U on vi-kill-line, which zsh documents as stopping
# at "wherever insert mode was last entered" -- so they work on a fresh prompt
# and then silently do nothing after any Esc-then-i excursion.
bindkey -M viins '^W' backward-kill-word
bindkey -M viins '^U' backward-kill-line

# Edit the current command line in $EDITOR (nvim): Esc then v, or ^X^E in
# insert mode. On :wq the buffer comes back to the prompt, not yet executed.
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey -M vicmd v edit-command-line
bindkey -M viins '^X^E' edit-command-line

# Make cursor fat and skinny

function zle-keymap-select {
  case $KEYMAP in
    vicmd)      echo -ne '\e[1 q' ;;  # Block (fat) cursor for normal mode
    viins|main) echo -ne '\e[5 q' ;;  # Beam (thin) cursor for insert mode
  esac
}
zle -N zle-keymap-select

# Also trigger cursor change on zsh line start
function zle-line-init {
  zle-keymap-select
}
zle -N zle-line-init

# Enable color formatting for prompt
autoload -U colors && colors

# ls -> eza (brew). Colours are ANSI slot names, so the termbg palette applies.
# Drop eza's everyday underlines (build files like README/Makefile, the x perm
# bit, headers). Values are ANSI slots, not colours; 0 = plain. Rare ones
# (mount points, broken symlinks) keep their underline.
export EZA_COLORS='bu=0:ux=32:hd=0'
alias ls='eza --icons=always --group-directories-first --sort=ext'
# tree: eza's tree view, two levels, gitignored stuff hidden (eza has no
# per-directory entry cap like `tree --filelimit`; -I 'glob|glob' for the rest).
alias tree='eza --tree --icons=always --level=2 --git-ignore'

# aliases
alias n="nvim"
alias c="claude"
# p: python3, not python: conda envs ship both and sit first in PATH when active;
# outside one only python3 exists.
alias p="python3"
# nq: networkQuality, with a reminder of the real name (a function, since an
# alias can't print and then run).
nq() { echo 'nq is an alias for networkQuality'; networkQuality "$@"; }
# cor: cordelia, same idea (the reminder on stderr, so a pipe gets cordelia's output only).
cor() { echo 'cor is an alias for cordelia' >&2; cordelia "$@"; }

# cheat [NAME]: render cheats/NAME.md from the dotfiles repo (glow, config in
# .config/glow); no NAME lists them. A unique prefix is enough (`cheat t` -> tmux.md).
cheat() {
  local link="$HOME/.zshrc" dir m
  dir="${link:A:h}/cheats"   # resolve the symlink to the repo, like dotcheck
  [ -z "$1" ] && { print -l "$dir"/*.md(:t:r); return; }   # names only: some sheets are links into their project's repo
  m=("$dir/$1".md(N) "$dir/$1"*.md(N))
  [ ${#m} -eq 0 ] && { echo "no sheet matching '$1' in $dir"; return 1; }
  (( $+commands[glow] )) || { cat "${m[1]}"; return; }
  # Piped, glow ignores its config, so the style is passed, and the width: 110 (as in glow.yml)
  # or the terminal's, if narrower. The sheets' ─── divider rows have a fixed length and would
  # wrap in a narrow terminal, so sed empties them and perl draws them back at the rendered
  # column widths (glow pads with no-break spaces). perl also blanks the first column's piece
  # of the header rule in a three-column sheet (section | command | does).
  sed -E 's/^\|[^|]*(\|[ ─]*─[ ─]*)+\|$/| | | |/' "${m[1]}" |
    glow -s "${link:A:h}/.config/glow/ansi.json" -w $(( COLUMNS < 110 ? COLUMNS : 110 )) - |
    perl -Mutf8 -CSD -pe 's/^(\s*)(─+)┼(?=─+┼)/$1 . (" " x length($2)) . "│"/e;
      s/(?<=│)(\h+)(?=│|$)/" " . ("─" x (length($1) - 2)) . " "/ge if /^\s*│\s*│\s*$/'
}

# t NAME [DIR]: attach to (or create) tmux session NAME, switch if already
# inside tmux. `t` alone lists sessions; `cheat tmux` for the keys.
t() {
  [ -z "$1" ] && { tmux ls 2>/dev/null || echo "no tmux sessions"; return; }
  tmux has-session -t "=$1" 2>/dev/null || tmux new-session -d -s "$1" -c "${2:-$PWD}"
  if [ -n "$TMUX" ]; then tmux switch-client -t "=$1"; else tmux attach -t "=$1"; fi
}

# Claude Code drops to 256 colours whenever $TMUX is set (pale logo); tmux.conf
# passes true colour through (xterm-ghostty:RGB), so opt out of the clamp.
export CLAUDE_CODE_TMUX_TRUECOLOR=1

# Change prompt style
NEWLINE=$'\n'
PROMPT="%{$fg[cyan]%}%n@%m %{$fg[green]%}%~ %# %{$reset_color%}"

# Wait less after Esc (units: hundredths of a second) 
export KEYTIMEOUT=1 # 50ms is a good starting point; try 1–10

# Fzf stuff
# fd is a fast, friendly replacement for `find`. fzf shells out to it to build
# its candidate lists very quickly. --strip-cwd-prefix => clean relative paths.
# NOTE: every continuation line needs a trailing backslash (the old config was
# missing one before .DS_Store, which silently broke that exclude).
export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --strip-cwd-prefix \
  --exclude .git \
  --exclude Library \
  --exclude node_modules \
  --exclude __pycache__ \
  --exclude .DS_Store'

# Ctrl-T (paste a file path into the command line) reuses the file list above.
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"

# The cd widget needs DIRECTORIES, not files -> note `--type d`.
export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --strip-cwd-prefix \
  --exclude .git \
  --exclude Library \
  --exclude node_modules \
  --exclude __pycache__ \
  --exclude .DS_Store'

# Appearance + previews. cat/ls previews need no extra tools (no bat required).
# --color=16: fzf's default 'dark' scheme is 256-color and ignores the terminal
# palette; the 16-color base follows it (termbg / themes/from-image).
# Same look as the tmux switcher (tmux.conf, prefix f): one rounded border in
# the text colour, and empty --pointer/--marker drop the left columns (the bar
# and the tick). With no tick, Tab-selected rows (^F is multi-select) turn
# magenta instead (selected-fg).
export FZF_DEFAULT_OPTS="
  --color=16,border:-1,selected-fg:magenta
  --height 60%
  --layout=reverse
  --border=rounded
  --inline-info
  --pointer=''
  --marker=''
"
export FZF_CTRL_T_OPTS="--preview '(cat {} 2>/dev/null || ls -la {}) | head -200'"
export FZF_ALT_C_OPTS="--preview 'ls -la {} | head -200'"

# Use nvim to read man pages
export MANPAGER='nvim +Man!'

# SCRIPTS

# script for daily notes

function daily() {
		(
	cd ~/Documents/DailyNotes || exit
	nvim "$(date +%Y-%m-%d).md"
)
}

# script to cd to developing projects
function dev() {
		cd ~/Documents/Developing/
}

function doc() {
		cd ~/Documents/
}

# script for todos
function todo() {
  local file=~/Documents/DailyNotes/todos.md
  if [[ $# -eq 0 ]]; then
    nvim "$file"
    return
  fi
  mkdir -p "${file:h}"
  touch "$file"
  local today="# $(date +%Y-%m-%d)"
  if ! grep -Fxq "$today" "$file"; then
    [[ -s "$file" ]] && echo "" >> "$file"
    echo "$today" >> "$file"
  fi
  echo "$*" >> "$file"
}

# One-shot shell for tmux's prefix o popup (tmux.conf): exits after the first
# command that succeeds, so the popup vanishes; a failing command (typo, no such
# file) keeps the prompt so the error can be read. Jobs put in the background
# with & outlive the shell (no_hup), so `open x.pdf` and `sioyek x.pdf &` both
# work; a GUI app run in the foreground holds the popup open until it quits.
if [[ -n $TMUX_ONESHOT ]]; then
  setopt no_hup no_check_jobs
  _oneshot_precmd() {
    local rc=$?
    (( _oneshot_n++ )) && (( rc == 0 )) && exit
  }
  precmd_functions+=(_oneshot_precmd)
fi

# Bookmarked URLs (MYSKY_STAGE_FEED etc.); lives outside the repo, see links.zsh.
[ -f ~/.config/zsh/links.zsh ] && source ~/.config/zsh/links.zsh

# if something is below this I didn't write it

[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
export PATH="$HOME/.local/bin:$PATH"
export PATH="/opt/homebrew/opt/rustup/bin:$HOME/.cargo/bin:$PATH"  # rust: brew rustup (keg-only) + cargo install bins

# ---------------------------------------------------------------------------
# fzf keybindings (defined AFTER sourcing fzf so the widgets exist)
#   ^F  pick a file, paste its path at the cursor      e.g.  v ^F
#   ^G  cd into a directory under the current folder
#   ^R  search command history                         (fzf default)
#   **  fuzzy-complete a TYPED path, then press TAB:
#         mv ~/Downloads/**<TAB> .          (grab a file from Downloads)
#         mv report.pdf ~/Documents/**<TAB> (fuzzy-pick a destination)
#         cd ~/Documents/**<TAB>            (fuzzy-pick a dir to enter)
# (Alt/Option is unreliable on macOS, so the cd widget is on ^G, not Alt-C.)
# ---------------------------------------------------------------------------
bindkey '^F' fzf-file-widget
bindkey '^G' fzf-cd-widget

# dotcheck: verify every tracked dotfile is still symlinked into the repo.
# Catches the rare case where an editor replaced a symlink with a real copy
# (a "detached" config). Run it after big editor/app config changes.
# Locates the repo by following ~/.zshrc's own symlink, so it works no matter
# where the repo was cloned. Override with: export DOTFILES_DIR=/path/to/repo
dotcheck() {
  local link="$HOME/.zshrc" repo
  repo="${DOTFILES_DIR:-${link:A:h}}"   # :A resolve symlink, :h strip filename
  [[ -x "$repo/hooks/pre-push" ]] || { echo "no dotfiles repo found (looked in $repo)"; return 1; }
  "$repo/hooks/pre-push" && echo "all tracked dotfiles linked ✔"
}

# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
__conda_setup="$('/Users/jplk/miniconda3/bin/conda' 'shell.zsh' 'hook' 2> /dev/null)"
if [ $? -eq 0 ]; then
    eval "$__conda_setup"
else
    if [ -f "/Users/jplk/miniconda3/etc/profile.d/conda.sh" ]; then
        . "/Users/jplk/miniconda3/etc/profile.d/conda.sh"
    else
        export PATH="/Users/jplk/miniconda3/bin:$PATH"
    fi
fi
unset __conda_setup
# <<< conda initialize <<<

# The following lines have been added by Docker Desktop to enable Docker CLI completions.
fpath=(/Users/jplk/.docker/completions $fpath)
autoload -Uz compinit
(( ${+_comps[docker]} )) || compinit
# End of Docker CLI completions

# zsh-patina syntax highlighting; must stay last (hooks zle after everything
# above has defined its widgets). Theme: ~/.config/zsh-patina/.
eval "$(/opt/homebrew/opt/zsh-patina/bin/zsh-patina activate)"
