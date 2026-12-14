# Lakeside: a quiet two-line prompt. Teal = folder, pine green = git branch.
# The arrow turns rust if the last command failed.
# Colours 0-15 come from the Lakeside Terminal profile.

# Only Apple Terminal is set up with the icon font; elsewhere stay plain
if [[ $TERM_PROGRAM == Apple_Terminal ]]; then
  _lake_dir=$'  ' _lake_git=$' '
else
  _lake_dir='' _lake_git=''
fi

ZSH_THEME_GIT_PROMPT_PREFIX="   %F{10}${_lake_git}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%f"
ZSH_THEME_GIT_PROMPT_DIRTY=" %F{11}*"
ZSH_THEME_GIT_PROMPT_CLEAN=""

PROMPT=$'\n'"%F{14}${_lake_dir}%~%f"'$(git_prompt_info)'$'\n''%(?.%F{6}.%F{9})❯%f '
RPROMPT='%(?..%F{9}exit %?%f)'
