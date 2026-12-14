# Lakeside

A calm macOS Terminal theme in the colours of a lake photo: teal water, dark pines, pale sky and a rust-red roof.

![Preview](preview.png)

## Commands

| Command | Shows |
|---|---|
| `btop` | Live dashboard: CPU, GPU, memory, disks, network, processes |
| `sysinfo` | Details about the Mac |
| `topcpu`, `topmem` | The busiest processes |
| `drives` | Every disk and how full it is |
| `space` | What is using space in the current folder |
| `fileinfo <file>` | Everything about a file |
| `ls`, `ll`, `la`, `lt` | File listings with icons |
| `lakeside_greeting` | The greeting again |

## Setting it up on another Mac

1. Install [Oh My Zsh](https://ohmyz.sh) and [Homebrew](https://brew.sh).
2. Install the tools. On older macOS versions Homebrew may try to compile these; conda-forge has ready-made builds.

   ```sh
   brew install eza bat fzf btop fastfetch dust duf zsh-autosuggestions zsh-syntax-highlighting
   brew install --cask font-jetbrains-mono-nerd-font
   ```

3. From this folder, copy the files. This replaces any existing btop and fastfetch settings.

   ```sh
   mkdir -p ~/.config/lakeside ~/.config/btop/themes ~/.config/fastfetch
   cp lakeside.zsh Lakeside.terminal ~/.config/lakeside/
   cp lakeside.zsh-theme ~/.oh-my-zsh/custom/themes/
   cp btop/btop.conf ~/.config/btop/
   cp btop/themes/lakeside.theme ~/.config/btop/themes/
   cp fastfetch/config.jsonc ~/.config/fastfetch/
   ```

4. In `~/.zshrc`, set `ZSH_THEME="lakeside"` and add this as the last line:

   ```sh
   [ -f "$HOME/.config/lakeside/lakeside.zsh" ] && . "$HOME/.config/lakeside/lakeside.zsh"
   ```

5. Run `open ~/.config/lakeside/Lakeside.terminal`, then make Lakeside the default in Terminal > Settings > Profiles.
