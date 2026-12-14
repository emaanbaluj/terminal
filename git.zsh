# Git with some personality. Reacts after git commands you type; never runs or changes them.
# Turn it off with LAKE_GIT_FUN=0 in ~/.zshrc.
_lg_node=$'\e[48;5;4m  \e[0m'
_lg_tag() { REPLY=$'\e[48;5;4;38;5;15m'" ${(V)1} "$'\e[0m' }
_lg_pick() { REPLY=${@[$(( RANDOM % $# + 1 ))]} }
_lg_say() { print -r -- "  $1" }
_lg_git() { command git --no-optional-locks "$@" 2>/dev/null }
_lg_dots() {                              # up to 8 commits on a line
  local -i i n=$(( $1 > 8 ? 8 : $1 )); REPLY='──'
  for (( i = 0; i < n; i++ )); do REPLY+="${_lg_node}──"; done
  (( $1 > 8 )) && REPLY+="… "
}
_lg_plural() { (( $1 == 1 )) && REPLY="1 $2" || REPLY="$1 ${2}s" }

_lg_before() {
  _lg_subs=() _lg_line=$3
  [[ ${LAKE_GIT_FUN:-1} == 0 || $3 != *git* ]] && return
  emulate -L zsh
  local -a words; words=(${(z)3})
  local w; local -i start=1 seen=0
  for w in $words; do
    if [[ $w == (';'|'&&'|'||'|'|'|'&') ]]; then start=1 seen=0
    elif (( start )); then start=0; [[ $w == git ]] && seen=1
    elif (( seen )); then
      [[ $w == (-C|--git-dir*|--work-tree*) ]] && { _lg_subs=(); return }
      [[ $w == -* || $w == *=* ]] && continue
      _lg_subs+=($w); seen=0
    fi
  done
  (( $#_lg_subs )) || return
  [[ " $3 " == *' '(--help|-h|--dry-run|--abort)' '* ]] && { _lg_subs=(); return }
  _lg_head=$(_lg_git rev-parse -q --verify HEAD)
  _lg_branch=$(_lg_git symbolic-ref -q --short HEAD)
  _lg_up=$(_lg_git rev-parse -q --verify '@{u}')
}

_lg_after() {
  local -i code=$?
  (( $#_lg_subs )) || return $code
  local -a subs; subs=($_lg_subs); _lg_subs=()
  (( code == 130 )) && return $code
  _lg_react $code $subs
  return $code
}

_lg_react() {
  emulate -L zsh
  local -i code=$1 n; shift
  local sub head branch up REPLY a b msg stat
  local -a files
  head=$(_lg_git rev-parse -q --verify HEAD) branch=$(_lg_git symbolic-ref -q --short HEAD)
  files=(${(f)"$(_lg_git diff --name-only --diff-filter=U)"})
  if (( code )); then
    if (( $#files )) && [[ " $* " == *' '(merge|pull|rebase|cherry-pick|stash|revert)' '* ]]; then
      _lg_tag 'MERGE CONFLICT'; _lg_plural $#files file
      a=$REPLY; _lg_tag 'MERGE CONFLICT'
      print; _lg_say "$REPLY  two histories walked into $a"
      for a in ${files[1,5]}; do _lg_say "  <<<< ${(V)a} >>>>"; done
      (( $#files > 5 )) && _lg_say "  and $(( $#files - 5 )) more"
      _lg_say 'Fix the files, then git add them. git status shows the next step.'
    elif [[ ${@[-1]} == push ]]; then _lg_say "push didn't land. Git's reason is just above."
    elif [[ ${@[-1]} == commit ]]; then _lg_pick 'No commit was made.' 'Nothing committed. Commitment issues?'; _lg_say $REPLY
    fi
    return
  fi
  for sub in ${(u)@}; do
    case $sub in
      commit)
        [[ -z $head || $head == $_lg_head ]] && continue
        msg=$(_lg_git log -1 --format=%s); stat=$(_lg_git show --shortstat --format= HEAD)
        n=$(_lg_git rev-list --count --since=midnight --fixed-strings --author="<$(_lg_git config user.email)>" HEAD)
        _lg_tag "${head[1,7]}"
        print
        if [[ $_lg_line == *--amend* ]]; then _lg_say "${_lg_node}──${_lg_node}──$REPLY  ${(V)msg[1,60]}"; _lg_say 'Amended. That never happened.'; continue
        elif [[ -z $_lg_head ]]; then _lg_say "$REPLY  ${(V)msg[1,60]}"; _lg_say 'First commit. Every big repo started like this.'; continue; fi
        _lg_say "${_lg_node}──${_lg_node}──$REPLY  ${(V)msg[1,60]}"
        [[ -n $stat ]] && _lg_say "${stat# }"
        if [[ ${(L)msg} == (wip|fix|fixes|update|updates|stuff|changes|test|asdf|.|final|temp|tmp) ]]; then
          _lg_pick "\"${(V)msg}\". Future you will have questions." "\"${(V)msg}\". Bold. Mysterious." "git blame is going to love \"${(V)msg}\"."
        elif (( $(date +%-H) < 5 )); then _lg_pick 'Committed after midnight. Review this one tomorrow.' 'Late-night commit. git blame knows what time it was.'
        elif (( n > 0 && n % 10 == 0 )); then REPLY="$n commits today. The graph is glowing."
        else _lg_pick 'Saved to history.' 'One more dot on the graph.' 'HEAD moved up in the world.' 'Committed. No takebacks (except reset, revert and amend).'; fi
        a=$REPLY; _lg_plural $n commit; _lg_say "$a  ($REPLY today)" ;;
      push)
        [[ $_lg_line == *(--delete|' -d '|--tags)* ]] && continue
        up=$(_lg_git rev-parse -q --verify '@{u}'); b=$(_lg_git rev-parse --abbrev-ref '@{u}')
        [[ -z $up ]] && continue
        if [[ -z $_lg_up ]]; then n=1; msg="$branch is on the remote now. Hello, world."
        elif [[ $up == $_lg_up ]]; then _lg_say 'Nothing to push. Local and remote agree on everything.'; continue
        else
          n=$(_lg_git rev-list --count "$_lg_up..$up"); _lg_plural $n commit
          if [[ $_lg_line == *(--force|' -f')* ]]; then msg="Force pushed. History has been... edited."
          elif (( $(date +%u) == 5 && $(date +%-H) >= 15 )); then msg="$REPLY shipped. On a Friday afternoon. Brave."
          else a=$REPLY; _lg_pick 'Works on their machine now too.' 'Now it is everyone'\''s problem.' 'Safe from coffee spills.' 'CI, be kind.'; msg="$a shipped. $REPLY"; fi
        fi
        _lg_tag $branch; a=$REPLY; _lg_dots $n; _lg_row=$REPLY; _lg_tag $b
        print; _lg_say "${a}${_lg_row}▶ $REPLY"; _lg_say "$msg" ;;
      pull)
        if [[ $head == $_lg_head ]]; then _lg_say 'Already up to date. Nobody else is working either.'; continue; fi
        n=$(_lg_git rev-list --count "${_lg_head:+$_lg_head..}$head"); b=$(_lg_git rev-parse --abbrev-ref '@{u}')
        _lg_tag ${b:-remote}; a=$REPLY; _lg_dots $n; _lg_row=$REPLY; _lg_tag ${branch:-HEAD}
        print; _lg_say "${a}${_lg_row}▶ $REPLY"; _lg_plural $n commit; _lg_say "$REPLY pulled in. Caught up." ;;
      fetch)
        n=$(_lg_git rev-list --count 'HEAD..@{u}')
        (( n )) && { _lg_plural $n commit; _lg_say "$REPLY waiting upstream. git pull when ready." } ;;
      merge|rebase)
        [[ $head == $_lg_head || -z $head ]] && continue
        if [[ $sub == rebase ]]; then
          print; _lg_tag ${branch:-HEAD}; _lg_say "${_lg_node}──${_lg_node}──${_lg_node}──${_lg_node}──$REPLY"; _lg_say 'Rebased. Like it was always a straight line.'
        elif _lg_git rev-parse -q --verify 'HEAD^2' >/dev/null; then
          _lg_tag ${branch:-HEAD}; print
          _lg_say "${_lg_node}──${_lg_node}──────${_lg_node}──$REPLY"; _lg_say "     ╰──${_lg_node}──╯"; _lg_say 'Merged. Two histories, one future.'
        else print; _lg_tag ${branch:-HEAD}; _lg_say "${_lg_node}──${_lg_node}──$REPLY"; _lg_say 'Fast-forward. The best kind of merge: no drama.'; fi ;;
      switch|checkout)
        [[ $branch == $_lg_branch ]] && continue
        if [[ -z $branch ]]; then _lg_say 'Detached HEAD. Not as painful as it sounds. git switch - takes you back.'; continue; fi
        _lg_tag ${_lg_branch:-detached}; a=$REPLY; _lg_tag $branch
        print; _lg_say "$a ──▶ $REPLY"
        [[ $_lg_line =~ ' (-[a-zA-Z]*[bcBC]|--create|--orphan)[ =]' ]] && _lg_say 'New branch. Go break things safely.' ;;
      stash)
        n=$(_lg_git rev-list --walk-reflogs --count refs/stash)
        if [[ $_lg_line == *(pop|apply)* ]]; then _lg_say 'Unstashed. You did remember it was there!'
        elif [[ $_lg_line != *(list|show|drop|clear|branch)* ]] && (( n )); then
          _lg_plural $n stash; [[ $n -gt 1 ]] && REPLY="$n stashes"
          _lg_say "Swept under the rug. ($REPLY in there)"; fi ;;
      reset) [[ $_lg_line == *--hard* ]] && _lg_say 'Hard reset. Lost a commit? git reflog remembers it.' ;;
      init) _lg_say 'Empty repo. Full of potential.' ;;
      clone) _lg_say 'Cloned. Every commit, every bug, all yours.' ;;
    esac
  done
}
typeset -ga _lg_subs=()
typeset -g _lg_line='' _lg_head='' _lg_branch='' _lg_up='' _lg_row=''
autoload -Uz add-zsh-hook
add-zsh-hook preexec _lg_before
precmd_functions=(_lg_after ${precmd_functions:#_lg_after})      # first, so it sees git's own exit code

# `graph`: your commit history, drawn
graph() {
  command git --no-pager -c log.graphColors=white log --graph --all --color=always -${1:-20} \
    --format=$'%x1b[48;5;4;38;5;15m %h %x1b[0m%C(auto)%d%C(reset) %s  %C(brightblack)%an, %ar%C(reset)'
}
