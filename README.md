# emaan-terminal

My macOS Terminal: black background, electric blue (`#1433FF`), white text, live stats, AI usage and Spotify.

![Preview](preview.png)

## Commands

| Command | What it does |
|---|---|
| `Ctrl-S` | Shows the greeting again, any time you're at the prompt |
| `cd <folder>` | Moves there and shows a card of what's inside |
| `f` | Browse files with a live preview |
| `ls`, `ll`, `la`, `lt` | File listings with icons |
| `fileinfo <file>` | Everything about a file |
| `graph` | Your git history, drawn. `graph 50` shows more |
| `ai` | Usage for Claude Code, Antigravity and OpenCode. Click one to open it |
| `music` | Current song, its cover in blocks, and recently played |
| `btop` | Live dashboard |
| `sysinfo`, `drives`, `space` | Mac details, disks, what is using space |
| `topcpu`, `topmem` | Busiest processes |

## The prompt

Shows only what applies: folder, read-only, git branch, Python environment, Node version, SSH or container, exit code, and time taken (3 seconds or more).

Git: `+` staged, `~` changed, `?` new, `!` conflicts, `↑` to push, `↓` to pull, then the repo's mood. After a commit, push, pull or merge it draws a small commit graph and comments on it. Set `LAKE_GIT_FUN=0` in `~/.zshrc` to turn that off.

## Setting it up on another Mac

1. Install [Oh My Zsh](https://ohmyz.sh) and [Homebrew](https://brew.sh).
2. Install the tools. On older macOS versions Homebrew may try to compile some of these; conda-forge has ready-made builds.

   ```sh
   brew install eza bat fzf btop fastfetch dust duf zsh-autosuggestions zsh-syntax-highlighting
   brew install --cask font-terminess-ttf-nerd-font
   ```

3. From this folder, copy the files. This replaces any existing btop and fastfetch settings.

   ```sh
   mkdir -p ~/.config/lakeside ~/.config/btop/themes ~/.config/fastfetch
   cp lakeside.zsh git.zsh ai_usage.py music.py preview.sh "Emaan Blue.terminal" ~/.config/lakeside/
   cp lakeside.zsh-theme ~/.oh-my-zsh/custom/themes/
   cp btop/btop.conf ~/.config/btop/
   cp btop/themes/emaan-blue.theme ~/.config/btop/themes/
   cp fastfetch/config.jsonc ~/.config/fastfetch/
   ```

4. In `~/.zshrc`, set `ZSH_THEME="lakeside"` and add this as the last line:

   ```sh
   [ -f "$HOME/.config/lakeside/lakeside.zsh" ] && . "$HOME/.config/lakeside/lakeside.zsh"
   ```

5. Run `open ~/.config/lakeside/"Emaan Blue.terminal"`, then make Emaan Blue the default in Terminal > Settings > Profiles.
6. For recently played songs, run `music setup`. The sign-in stays on that Mac, outside this folder.

## Linux version

The same design for Ubuntu is on the [`linux` branch](https://github.com/emaanbaluj/terminal/tree/linux). Keep the branches separate: merging `linux` into `main` replaces the Mac version.
