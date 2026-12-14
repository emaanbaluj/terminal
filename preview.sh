#!/bin/bash
# Preview pane for `f`: a folder's contents, or the start of a file
p=$1
blue=$'\e[48;5;4;38;5;15m'; off=$'\e[0m'
if [ -d "$p" ]; then
  printf '%s  %s %s\n\n' "$blue" "$(basename -- "$(cd -- "$p" 2>/dev/null && pwd)")" "$off"
  eza --tree --level=2 --group-directories-first --no-quotes --icons=always --color=always -- "$p" 2>/dev/null | tail -n +2 | head -200
else
  printf '%s  %s %s\n%s\n\n' "$blue" "${p##*/}" "$off" "$(stat -c %s -- "$p") bytes, changed $(date -r "$p" '+%d %b %Y %H:%M')"
  if [ ! -s "$p" ]; then echo "(empty)"
  elif file -b --mime-encoding -- "$p" | grep -q binary; then file -b -- "$p"
  else bat --color=always --style=numbers --line-range=:200 -- "$p"; fi
fi
