#!/bin/bash
# Set up the Lakeside terminal inside Ubuntu. Run it from this repo: bash linux/setup.sh
set -e
cd "$(dirname "$0")/.."
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq zsh git tmux neovim eza bat fzf btop fastfetch duf du-dust file man-db zsh-autosuggestions zsh-syntax-highlighting
mkdir -p ~/.local/bin ~/.config/lakeside ~/.config/btop/themes ~/.config/fastfetch
ln -sf /usr/bin/batcat ~/.local/bin/bat          # Ubuntu calls bat "batcat"
[ -d ~/.oh-my-zsh ] || git clone -q --depth 1 https://github.com/ohmyzsh/ohmyzsh ~/.oh-my-zsh
cp lakeside.zsh git.zsh ai_usage.py preview.sh ~/.config/lakeside/
chmod +x ~/.config/lakeside/preview.sh
cp lakeside.zsh-theme ~/.oh-my-zsh/custom/themes/
cp btop/btop.conf ~/.config/btop/
cp btop/themes/emaan-blue.theme ~/.config/btop/themes/
cp fastfetch/config.jsonc ~/.config/fastfetch/
grep -qs 'lakeside.zsh' ~/.zshrc || cat >> ~/.zshrc <<'Z'

export PATH="$HOME/.local/bin:$PATH"
export ZSH="$HOME/.oh-my-zsh"
export EDITOR=nvim
ZSH_THEME="lakeside"
plugins=(git)
source $ZSH/oh-my-zsh.sh

# Lakeside terminal look (keep this last)
[ -f "$HOME/.config/lakeside/lakeside.zsh" ] && . "$HOME/.config/lakeside/lakeside.zsh"
Z
sudo chsh -s "$(command -v zsh)" "$(id -un)"
echo "Done. Open a new shell to see it."
