# Lakeside: a two-line prompt that only shows what matters right now.
# Line 1: SSH/container, folder, read-only, git, Python, Node. Line 2: the arrow.
# Right side: exit code, time taken, then live stats (from lakeside.zsh).
zmodload zsh/datetime
autoload -Uz add-zsh-hook

# Only Apple Terminal is set up with the icon font; elsewhere stay plain
if [[ $TERM_PROGRAM == Apple_Terminal ]]; then
  _lake_dir=$'  ' _lake_git=$' ' _lake_lock=$' ' _lake_py=$' ' _lake_node=$' '
else
  _lake_dir='' _lake_git='' _lake_lock='' _lake_py='py ' _lake_node='node '
fi

# Let this theme show Python environments, instead of them editing the prompt
export VIRTUAL_ENV_DISABLE_PROMPT=1 CONDA_CHANGEPS1=false

# --- Git: branch  +staged ~changed ?untracked !conflicts  ↑ahead ↓behind ---
_lake_git_prompt() {
  emulate -L zsh
  local line branch oid out
  local -i staged=0 changed=0 new=0 conflict=0 ahead=0 behind=0
  while IFS= read -r line; do
    case $line in
      '# branch.oid '*) oid=${line#\# branch.oid } ;;
      '# branch.head '*) branch=${line#\# branch.head } ;;
      '# branch.ab '*) ahead=${${line#*+}%% *} behind=${line##*-} ;;
      [12]' '*) [[ $line[3] != . ]] && (( staged++ )); [[ $line[4] != . ]] && (( changed++ )) ;;
      'u '*) (( conflict++ )) ;;
      '? '*) (( new++ )) ;;
    esac
  done < <(command git --no-optional-locks status --porcelain=v2 --branch 2>/dev/null)
  [[ -z $branch ]] && return 0
  [[ $branch == '(detached)' ]] && branch="detached at ${oid[1,7]}"
  out="   ${_lake_git}${branch//\%/%%}"
  (( staged )) && out+=" %F{2}+${staged}%f"
  (( changed )) && out+=" %F{3}~${changed}%f"
  (( new )) && out+=" ?${new}"
  (( conflict )) && out+=" %F{9}!${conflict}%f"
  (( ahead )) && out+=" ↑${ahead}"
  (( behind )) && out+=" %F{3}↓${behind}%f"
  # How the repo feels about it
  if [[ ${LAKE_GIT_FUN:-1} != 0 ]]; then
    local mood=''
    if (( conflict )); then mood='make peace'
    elif [[ $branch == detached* ]]; then mood='headless'
    elif (( ahead && behind )); then mood="it's complicated"
    elif (( staged + changed + new >= 15 )); then mood='commit already!'
    elif (( staged && ! changed )); then mood='commit me'
    elif (( staged + changed + new )); then mood='uncommitted'
    elif (( ahead )); then mood='push me'
    elif (( behind )); then mood='pull me'
    else mood='squeaky clean'; fi
    out+="  %F{8}${mood}%f"
  fi
  print -rn -- $out
}
# Run it in the background, so big repos never hold up the prompt
if (( $+functions[_omz_register_handler] )); then
  _omz_register_handler _lake_git_prompt
  _lake_git_show='${_OMZ_ASYNC_OUTPUT[_lake_git_prompt]}'
else
  _lake_git_show='$(_lake_git_prompt)'
fi

# --- Where am I: worked out once ---
_lake_where=''
[[ -n $SSH_CONNECTION ]] && _lake_where='%K{3}%F{0} ssh %n@%m %f%k '
[[ -f /.dockerenv || -f /run/.containerenv || -n $container ]] && _lake_where+='%K{3}%F{0} container %f%k '

# --- Python and Node, only when they apply ---
typeset -gA _lake_node_seen
_lake_env() {
  emulate -L zsh
  local out='' py='' dir=$PWD node v
  if [[ -n $VIRTUAL_ENV ]]; then
    py=${VIRTUAL_ENV:t}
    [[ $py == (.venv|venv|env|.env) ]] && py=${VIRTUAL_ENV:h:t}
  elif [[ -n $CONDA_DEFAULT_ENV ]]; then py=${CONDA_DEFAULT_ENV:t}
  elif [[ -n $PYENV_VERSION ]]; then py=$PYENV_VERSION
  elif (( $+commands[pyenv] )) && [[ -r .python-version ]]; then py=$(<.python-version); py=${py%%$'\n'*}
  fi
  [[ -n $py ]] && out+="   ${_lake_py}${${(V)py}//\%/%%}"
  while true; do
    if [[ -f $dir/package.json || -f $dir/.nvmrc ]]; then
      node=$(whence -p node)
      if [[ -n $node ]]; then
        [[ -z ${_lake_node_seen[$node]} ]] && _lake_node_seen[$node]=$(command node --version 2>/dev/null)
        v=${_lake_node_seen[$node]}
        [[ -n $v ]] && out+="   ${_lake_node}${v}"
      fi
      break
    fi
    [[ $dir == / || $dir == $HOME ]] && break
    dir=${dir:h}
  done
  _lake_env_text=$out
  _lake_ro=''; [[ -w $PWD ]] || _lake_ro=" %F{9}${_lake_lock}read-only%f"
}

# --- How long the last command took, if 3 seconds or more ---
_lake_timer_start() { _lake_t0=$EPOCHREALTIME }
_lake_timer_stop() {
  _lake_took=''
  if [[ -n $_lake_t0 ]]; then
    local -i s=$(( EPOCHREALTIME - _lake_t0 ))
    if (( s >= 3600 )); then _lake_took="took $(( s / 3600 ))h $(( s % 3600 / 60 ))m  "
    elif (( s >= 60 )); then _lake_took="took $(( s / 60 ))m $(( s % 60 ))s  "
    elif (( s >= 3 )); then _lake_took="took ${s}s  "; fi
  fi
  _lake_t0=''
}
typeset -g _lake_t0='' _lake_took='' _lake_env_text='' _lake_ro=''
add-zsh-hook preexec _lake_timer_start
precmd_functions=(_lake_timer_stop ${precmd_functions:#_lake_timer_stop})
add-zsh-hook precmd _lake_env

PROMPT=$'\n''${_lake_where}'"%K{4}%F{15} ${_lake_dir}%(5~|…/%3~|%~) %f%k"'${_lake_ro}'"${_lake_git_show}"'${_lake_env_text}'$'\n''%(?.%K{4}.%K{9})%F{15}❯%f%k '
RPROMPT='%(?..%F{9}exit %?%f  )${_lake_took}'
