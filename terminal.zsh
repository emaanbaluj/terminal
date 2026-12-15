# Lakeside terminal extras. Sourced at the end of ~/.zshrc.
[[ -o interactive ]] || return 0

# --- Fuzzy search: Ctrl-R history, Ctrl-T files ---
export FZF_DEFAULT_OPTS='--height=40% --layout=reverse --border --color=fg:-1,bg+:4,fg+:15,hl:-1:underline,hl+:15:underline,pointer:15,prompt:-1,info:-1,border:-1,label:15,header:-1'
(( $+commands[fzf] )) && [[ -t 0 ]] && source <(fzf --zsh)

# --- Prettier files ---
export BAT_THEME=ansi
# File names in blue, folders in bold blue, details in grey
export EZA_COLORS='reset:di=1;39:fi=39:ex=39:ln=39:lp=39:or=91:da=39:sn=39:sb=39:uu=39:un=39:gu=39:gn=39:xx=39:ur=39:uw=39:ux=39:ue=39:gr=39:gw=39:gx=39:tr=39:tw=39:tx=39:hd=4;39'
export LSCOLORS=xxxxxxxxxxxxxxxxxxxxxx
zstyle ':completion:*' list-colors 'di=1' 'fi=0' 'ex=0' 'ln=0'
if (( $+commands[eza] )); then
  unalias ls ll la lt l 2>/dev/null
  _lake_eza=(--group-directories-first --no-quotes)
  [[ $TERM_PROGRAM == Apple_Terminal ]] && _lake_eza+=(--icons=auto)
  # Plain `ls` is pretty; `ls -anything`, pipes and scripts get the real ls
  function ls {
    if [[ -t 1 && ${@[(r)-*]} == '' ]]; then eza $_lake_eza "$@"; else command ls -G "$@"; fi
  }
  function ll { eza -lh --git $_lake_eza "$@" }
  function la { eza -lah --group --git $_lake_eza "$@" }
  function lt { eza --tree --level=2 $_lake_eza "$@" }
fi

# --- Live metrics: CPU, memory, disk, battery. Refreshed before every prompt ---
_lake_metrics() {
  local -a m
  m=(${(f)"$({ ps -A -o %cpu=; print -- ---; sysctl -n hw.logicalcpu hw.memsize hw.pagesize; vm_stat; df -k /System/Volumes/Data; pmset -g batt; } 2>/dev/null | awk '
    /^---/ {s=1; next}
    !s {cpu+=$1; next}
    s==1 && /^[0-9]+$/ {v[++n]=$1; next}
    /^Anonymous pages/ {a=$3+0} /^Pages purgeable/ {p=$3+0} /^Pages wired/ {w=$4+0} /occupied by compressor/ {c=$5+0}
    /^\/dev\// {dt=$2; df=$4}
    /InternalBattery/ {match($0,/[0-9]+%/); b=substr($0,RSTART,RLENGTH-1)}
    END {cpu/=v[1]; if(cpu>100)cpu=100; u=(a-p+w+c)*v[3]
      printf "%d\n%d\n%.1f\n%d\n%d\n%d\n%d\n%s\n", cpu, u*100/v[2], u/2^30, v[2]/2^30, (dt-df)*100/dt, df/2^20, dt/2^20, b}')"})
  _lake_cpu=${m[1]:-0} _lake_mem=${m[2]:-0} _lake_memu=$m[3] _lake_memt=$m[4]
  _lake_disk=${m[5]:-0} _lake_dfree=$m[6] _lake_dtot=$m[7] _lake_bat=$m[8]
  local c=default e=default b=default
  (( _lake_cpu >= 80 )) && c=9; (( _lake_mem >= 85 )) && e=9
  [[ -n $_lake_bat ]] && (( _lake_bat <= 20 )) && b=9
  _lake_stats="%F{$c}cpu ${_lake_cpu}%%  %F{$e}mem ${_lake_mem}%%${_lake_bat:+  %F{$b\}bat ${_lake_bat}%%}%f"
}
typeset -g _lake_stats=''
autoload -Uz add-zsh-hook
add-zsh-hook precmd _lake_metrics
RPROMPT='%(?..%F{9}exit %?%f  )${_lake_took}${_lake_stats}'

# --- Looking closer ---
alias sysinfo='fastfetch'                 # everything about this Mac
alias drives='duf --theme dark --only local'           # every disk and how full it is
alias space='dust --depth 2'              # what is using space in this folder
topcpu() { ps -A -r -o pid,%cpu,%mem,comm | head -${1:-11} }
topmem() { ps -A -m -o pid,%cpu,%mem,comm | head -${1:-11} }
fileinfo() {                              # everything about a file
  (( $# )) || { print 'usage: fileinfo <file>'; return 1 }
  local f
  for f in "$@"; do
    [[ -e $f ]] || { print "fileinfo: not found: $f"; return 1 }
    eza -ldh --group --inode --links --blocksize --created --modified --accessed --time-style=long-iso -- "$f"
    print; file -b -- "$f"; print; mdls -- "${f:A}"
  done
}

# --- Moving around files ---
# A small card for a folder: name, counts, first items, newest file. Shown after `cd`
_lake_card() {
  emulate -L zsh
  local -a dirs files all shown newest lines
  dirs=(*(N/)) files=(*(N^/)) newest=(*(N.om[1]))
  all=($dirs $files); shown=($all[1,12])
  local icon='' count="${#dirs} folders, ${#files} files" line
  [[ $TERM_PROGRAM == Apple_Terminal ]] && icon=$'  '
  (( $#dirs == 1 )) && count=${count/folders/folder}
  (( $#files == 1 )) && count=${count/files/file}
  print -r -- $'\n \e[48;5;4;38;5;15m'" ${icon}${${(V)PWD:t}:-/} "$'\e[0m'"  $count"
  if (( $#all )); then
    print -r -- $' \e[48;5;4m \e[0m'
    lines=(${(f)"$(eza -d --grid --width=$(( COLUMNS - 6 )) --color=always ${_lake_eza/auto/always} -- $shown 2>/dev/null)"})
    for line in $lines; do print -r -- $' \e[48;5;4m \e[0m  '"$line"; done
    print -r -- $' \e[48;5;4m \e[0m'
    line=''
    (( $#newest )) && line="newest: ${(V)newest[1]}"
    (( $#all > 12 )) && line="$(( $#all - 12 )) more, type ls${line:+   $line}"
    print -r -- $' \e[48;5;4m   \e[0m '"${line:-type f to browse}"
  else
    print -r -- $' \e[48;5;4m   \e[0m empty'
  fi
}
_lake_chpwd() {
  # Only for a cd you typed, not one inside a script or function
  [[ -t 1 && $ZSH_SUBSHELL -eq 0 && $ZSH_EVAL_CONTEXT == toplevel:shfunc ]] && (( $+commands[eza] )) && _lake_card
  return 0
}
add-zsh-hook chpwd _lake_chpwd

# `f` browses files with a live preview. You end up in the folder you stop in
f() {
  emulate -L zsh
  (( $+commands[fzf] )) || { print 'f needs fzf'; return 1 }
  local out key name start=$PWD item d=' ' g=' '
  local -a list r
  [[ $TERM_PROGRAM == Apple_Terminal ]] && d=$'' g=$''
  if (( $# )); then cd -q -- "$1" || return; fi
  while true; do
    list=()
    for item in *(ND/) *(ND^/); do
      [[ $item == *[$'\n\t']* ]] && continue
      if [[ -d $item ]]; then list+=("$d"$'\t'"$item"); else list+=("$g"$'\t'"$item"); fi
    done
    out=$(print -rl -- $list | fzf --height=80% --layout=reverse --border=rounded --border-label=" ${PWD/#$HOME/~} " \
      --delimiter=$'\t' --tabstop=3 --nth=2 --prompt=' search: ' --no-multi --info=inline-right \
      --header=$'enter open     left  back\nctrl-o in app  esc   stop here' \
      --expect=left,right,ctrl-o --preview="$HOME/.config/lakeside/preview.sh ./{2}" --preview-window='right,55%,border-left')
    r=("${(@f)out}"); key=$r[1]; name=${r[2]#*$'\t'}
    if [[ $key == left ]]; then cd -q ..; continue; fi
    [[ -z $name ]] && break
    if [[ $key == ctrl-o ]]; then open -- "./$name"
    elif [[ -d $name ]]; then cd -q -- "./$name" || break
    elif file -b --mime-encoding -- "./$name" | grep -q binary; then open -- "./$name"
    else bat --paging=always --style=numbers,header -- "./$name"
    fi
  done
  [[ $PWD != $start ]] && { OLDPWD=$start; _lake_card }
  return 0
}

# --- AI CLIs: limits and activity for Claude Code, Antigravity and OpenCode ---
# `ai` on its own opens a screen where you click an AI (or press 1-3) to start it here
ai() {
  if (( $# )) || [[ ! -t 0 || ! -t 1 ]]; then python3 ~/.config/lakeside/ai_usage.py "$@"; return; fi
  local pick
  pick=$(python3 ~/.config/lakeside/ai_usage.py pick) || return
  [[ -n $pick ]] && command "$pick"
}

# --- Spotify: current song, cover and recently played ---
music() { python3 ~/.config/lakeside/music.py "$@" }

# --- GitHub: profile, recent repos, issues and pull requests ---
# Fetching needs the PyGithub library, which lives in ~/terminal/venv
github() {
  local py=~/terminal/venv/bin/python
  [[ $1 == brief || ! -x $py ]] && py=python3
  $py ~/.config/lakeside/github.py "$@"
}

# --- Greeting: the lake from the wallpaper, by day and by night ---
_lake_bar() {                             # label percent detail
  local n=$(( ($2 + 5) / 10 )) c=4
  (( $2 >= 85 )) && c=9
  [[ $1 == battery ]] && { c=4; (( $2 <= 20 )) && c=9 }
  local full=${(l:n:: :)} rest=${(l:10-n:: :)}
  REPLY=$'\e[39m'"${(r:9:)1}"$'\e[48;5;'"${c}m${full}"$'\e[48;5;0m'"${rest}"$'\e[0;39m'" ${(l:3:)2}%  "$'\e[39m'"$3"
}
_lake_snapshot() {                        # one line about this Mac
  local boot up=''
  boot=${${$(sysctl -n kern.boottime)[(w)4]}%,}
  local -i s=$(( $(date +%s) - boot ))
  (( s >= 86400 )) && up="$(( s / 86400 ))d "
  print -r -- "macOS $(sw_vers -productVersion), Darwin $(uname -r), $(sysctl -n machdep.cpu.brand_string), up ${up}$(( s % 86400 / 3600 ))h"
}
lakeside_greeting() {
  local hour=${1:-$(date +%H)} name=${$(id -F 2>/dev/null)%% *}
  hour=$(( 10#$hour ))
  local -a sky scene tree info
  local hello line i art REPLY block=$'\e[48;5;4m \e[0m'
  if (( hour >= 6 && hour < 18 )); then
    sky=('      .--.' '   .-(    ).--.' '  (___________)      __')
    if (( hour < 12 )); then hello='Good morning' line='Mist is lifting off the water.'
    else hello='Good afternoon' line='Clouds over the lake. Plenty of light left.'; fi
  else
    sky=('    .        _.      .' '         .  (_(    .' '  .               .  __')
    if (( hour >= 18 && hour < 22 )); then hello='Good evening' line='The light is fading behind the hills.'
    else hello='Still up' line='The lake is asleep. Maybe you should be too.'; fi
  fi
  scene=($sky '        __       __/  \__' '  __/\_/  \_/\__/        \' ' #########################' '   ######   #########  ##' '      ####     ######')
  tree=('   #' '  ###' '  ###' ' #####' ' #####' '#######' '   #' '   #')   # each # is a solid blue block
  _lake_metrics
  info=($'\e[48;5;4;38;5;15m'" ${hello}${name:+, $name} "$'\e[0m' $'\e[39m'"$line" "$(_lake_snapshot)")
  _lake_bar cpu $_lake_cpu "load ${$(sysctl -n vm.loadavg)[(w)2]}"; info+=("$REPLY")
  _lake_bar memory $_lake_mem "${_lake_memu} of ${_lake_memt} GB"; info+=("$REPLY")
  _lake_bar disk $_lake_disk "${_lake_dfree} GB free of ${_lake_dtot}"; info+=("$REPLY")
  if [[ -n $_lake_bat ]]; then _lake_bar battery $_lake_bat "$(pmset -g batt | grep -oE 'discharging|finishing charge|not charging|charging|charged|AC attached' | head -1)"; info+=("$REPLY"); else info+=(''); fi
  info+=($'\e[39m'"$(date '+%A %d %B')")
  print
  for i in {1..8}; do
    art="${(r:27:)scene[i]}${(r:7:)tree[i]}"
    print -r -- $'\e[0m  '"${art//\#/$block}   ${info[i]}"$'\e[0m'
  done
  print
  ai brief
  music brief
  github brief
  (ai refresh &>/dev/null &); (music refresh &>/dev/null &); (github refresh &>/dev/null &)              # ready for the next window
}
if [[ -t 1 && $SHLVL -eq 1 && $TERM_PROGRAM == Apple_Terminal && $COLUMNS -ge 86 ]]; then
  lakeside_greeting
fi

# Ctrl-S shows the greeting again, and keeps whatever you were typing
_lake_show() {
  if (( COLUMNS < 86 )); then zle -M 'Make the window wider to see the lake (86 columns or more)'; return; fi
  zle -I
  lakeside_greeting </dev/null
}
zle -N _lake_show
setopt no_flow_control                    # otherwise Ctrl-S freezes the terminal
bindkey '^S' _lake_show

# --- Git with some personality ---
[[ -r ~/.config/lakeside/git.zsh ]] && source ~/.config/lakeside/git.zsh

# --- Autosuggestions (right arrow accepts), then highlighting, which must load last ---
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
_lake_share=/opt/homebrew/share
[[ -r $_lake_share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] && source $_lake_share/zsh-autosuggestions/zsh-autosuggestions.zsh
if [[ -r $_lake_share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source $_lake_share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  ZSH_HIGHLIGHT_STYLES[command]='fg=default'
  ZSH_HIGHLIGHT_STYLES[builtin]='fg=default'
  ZSH_HIGHLIGHT_STYLES[function]='fg=default'
  ZSH_HIGHLIGHT_STYLES[alias]='fg=default'
  ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=9,bold'
  ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=default'
  ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=default'
  ZSH_HIGHLIGHT_STYLES[path]='fg=default,underline'
fi
unset _lake_share
