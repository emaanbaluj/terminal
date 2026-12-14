# Lakeside terminal extras. Sourced at the end of ~/.zshrc.
[[ -o interactive ]] || return 0

# --- Fuzzy search: Ctrl-R history, Ctrl-T files ---
export FZF_DEFAULT_OPTS='--height=40% --layout=reverse --border --color=fg:7,bg+:0,fg+:15,hl:6,hl+:14,pointer:9,prompt:14,info:8,border:2'
(( $+commands[fzf] )) && [[ -t 0 ]] && source <(fzf --zsh)

# --- Prettier files ---
export BAT_THEME=ansi
if (( $+commands[eza] )); then
  unalias ls ll la lt l 2>/dev/null
  _lake_eza=(--group-directories-first)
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
  local c=8 e=8 b=8
  (( _lake_cpu >= 80 )) && c=9; (( _lake_mem >= 85 )) && e=9
  [[ -n $_lake_bat ]] && (( _lake_bat <= 20 )) && b=9
  _lake_stats="%F{$c}cpu ${_lake_cpu}%%  %F{$e}mem ${_lake_mem}%%${_lake_bat:+  %F{$b\}bat ${_lake_bat}%%}%f"
}
typeset -g _lake_stats=''
autoload -Uz add-zsh-hook
add-zsh-hook precmd _lake_metrics
RPROMPT='%(?..%F{9}exit %?%f  )${_lake_stats}'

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

# --- Greeting: the lake from the wallpaper, by day and by night ---
_lake_bar() {                             # label percent detail
  local n=$(( ($2 + 5) / 10 )) c=6
  (( $2 >= 85 )) && c=9
  [[ $1 == battery ]] && { c=6; (( $2 <= 20 )) && c=9 }
  local full=${(l:n::━:)} rest=${(l:10-n::━:)}
  REPLY=$'\e[38;5;7m'"${(r:9:)1}"$'\e[38;5;'"${c}m${full}"$'\e[38;5;0m'"${rest}"$'\e[38;5;7m'" ${(l:3:)2}%  "$'\e[38;5;8m'"$3"
}
lakeside_greeting() {
  local hour=${1:-$(date +%H)} name=${$(id -F 2>/dev/null)%% *}
  hour=$(( 10#$hour ))
  local -a sky scene tree info tint
  local hello line i REPLY
  if (( hour >= 6 && hour < 18 )); then
    sky=('      .--.' '   .-(    ).--.' '  (___________)      __')
    if (( hour < 12 )); then hello='Good morning' line='Mist is lifting off the water.'
    else hello='Good afternoon' line='Clouds over the lake. Plenty of light left.'; fi
  else
    sky=('    .        _.      .' '         .  (_(    .' '  .               .  __')
    if (( hour >= 18 && hour < 22 )); then hello='Good evening' line='The light is fading behind the hills.'
    else hello='Still up' line='The lake is asleep. Maybe you should be too.'; fi
  fi
  scene=($sky '        __       __/  \__' '  __/\_/  \_/\__/        \' ' ~~~~~~~~~~~~~~~~~~~~~~~~~' '   ~~~~   ~~~~~~   ~~~~~' '  ~~    ~~~~    ~~~    ~~')
  tree=('   ^' '  /|\' '  /|\' ' //|\\' ' //|\\' '///|\\\' '   |' '   |')
  tint=(7 7 7 2 2 6 14 6)
  _lake_metrics
  info=($'\e[1;38;5;14m'"${hello}${name:+, $name}"$'\e[0m' $'\e[38;5;7m'"$line" '')
  _lake_bar cpu $_lake_cpu "load ${$(sysctl -n vm.loadavg)[(w)2]}"; info+=("$REPLY")
  _lake_bar memory $_lake_mem "${_lake_memu} of ${_lake_memt} GB"; info+=("$REPLY")
  _lake_bar disk $_lake_disk "${_lake_dfree} GB free of ${_lake_dtot}"; info+=("$REPLY")
  if [[ -n $_lake_bat ]]; then _lake_bar battery $_lake_bat "$(pmset -g batt | grep -oE 'discharging|finishing charge|not charging|charging|charged|AC attached' | head -1)"; info+=("$REPLY"); else info+=(''); fi
  info+=($'\e[38;5;8m'"$(date '+%A %d %B')")
  print
  for i in {1..8}; do
    print -r -- "  "$'\e[38;5;'"${tint[i]}m${(r:27:)scene[i]}"$'\e[38;5;10m'"${(r:7:)tree[i]}"$'\e[0m'"   ${info[i]}"$'\e[0m'
  done
}
if [[ -t 1 && $SHLVL -eq 1 && $TERM_PROGRAM == Apple_Terminal && $COLUMNS -ge 86 ]]; then
  lakeside_greeting
fi

# --- Autosuggestions (right arrow accepts), then highlighting, which must load last ---
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
_lake_share=/opt/homebrew/share
[[ -r $_lake_share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] && source $_lake_share/zsh-autosuggestions/zsh-autosuggestions.zsh
if [[ -r $_lake_share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source $_lake_share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  ZSH_HIGHLIGHT_STYLES[command]='fg=10'
  ZSH_HIGHLIGHT_STYLES[builtin]='fg=10'
  ZSH_HIGHLIGHT_STYLES[function]='fg=10'
  ZSH_HIGHLIGHT_STYLES[alias]='fg=10'
  ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=9,bold'
  ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=11'
  ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=11'
  ZSH_HIGHLIGHT_STYLES[path]='fg=14'
fi
unset _lake_share
