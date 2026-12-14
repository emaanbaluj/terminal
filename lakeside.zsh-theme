# Lakeside: a quiet two-line prompt. Blue = folder, blue text = git branch.
# The arrow turns rust if the last command failed.
# Colours 0-15 come from the Lakeside Terminal profile.

# Only Apple Terminal is set up with the icon font; elsewhere stay plain
if [[ $TERM_PROGRAM == Apple_Terminal ]]; then
  _lake_dir=$'  ' _lake_git=$' '
else
  _lake_dir='' _lake_git=''
fi

ZSH_THEME_GIT_PROMPT_PREFIX="   %f${_lake_git}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%f"
ZSH_THEME_GIT_PROMPT_DIRTY=" %f*"
ZSH_THEME_GIT_PROMPT_CLEAN=""

PROMPT=$'\n'"%K{4}%F{15} ${_lake_dir}%~ %f%k"'$(git_prompt_info)'$'\n''%(?.%F{4}.%F{9})❯%f '
RPROMPT='%(?..%F{9}exit %?%f)'
