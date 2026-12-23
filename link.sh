#!/bin/bash
set -e

DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$HOME/.config"

backup_and_link() {
  local src=$1
  local dest=$2
  local backup

  if [ -L "$dest" ] && [ "$(readlink -- "$dest")" = "$src" ]; then
    return
  fi

  if [ -e "$dest" ] || [ -L "$dest" ]; then
    backup=$(mktemp -d "${dest}.backup.XXXXXX")
    echo "Backing up $dest to $backup/"
    mv -- "$dest" "$backup/"
  fi

  ln -sT -- "$src" "$dest"
  echo "Linked $dest -> $src"
}

# Files/folders to put directly in home (except .ssh/config handled separately)
home_items=(
  ".bashrc"
  ".clang-format"
  ".gitconfig"
  ".gitignore"
  ".pylintrc"
  ".zshrc"
)

# Folders to put inside ~/.config
config_items=(
  "nvim"
  "zsh"
  "tmux"
  "ghostty"
  "hypr"
  "waybar"
  "wofi"
  "rofi"
  "kwin"
  "dunst"
  "avizo"
  "codeforces_test.sh"
  "kitty"
)

# Ensure ~/.config exists
mkdir -p "$CONFIG_DIR"

# Symlink files/folders directly in home
for item in "${home_items[@]}"; do
  backup_and_link "$DOTFILES_DIR/$item" "$HOME/$item"
done

# Link SSH config only when a local source exists.
if [ -f "$DOTFILES_DIR/.ssh/config" ]; then
  mkdir -p -m 700 "$HOME/.ssh"
  backup_and_link "$DOTFILES_DIR/.ssh/config" "$HOME/.ssh/config"
fi

# Handle systemd user units separately
mkdir -p "$CONFIG_DIR/systemd/user" 2> /dev/null
backup_and_link "$DOTFILES_DIR/tmux/tmux.service" "$CONFIG_DIR/systemd/user/tmux.service"

# Symlink config folders in ~/.config
for item in "${config_items[@]}"; do
  backup_and_link "$DOTFILES_DIR/$item" "$CONFIG_DIR/$item"
done

echo "All dotfiles symlinked successfully!"

