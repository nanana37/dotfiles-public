#!/bin/bash
#
# GNU Stow is a symlink farm manager
# https://www.gnu.org/software/stow/manual/stow.html
#

# Get argument
action="$1"

if [ "$action" == "--help" ]; then
  echo "Usage: $0 [--unstow]"
  exit 0
fi

# Prepare the directory structure
mkdir -p "$HOME"/.config

# Define packages to ignore on Linux/macOS
IGNORE_ON_LINUX="aerospace karabiner"
IGNORE_ON_MACOS=""
IGNORE_ON_WSL="git"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/lib/os.sh"

OS="$(detect_os)"
WSL=0
if is_wsl; then
  WSL=1
fi

echo "Detected OS: $OS"
if [ "$WSL" -eq 1 ]; then
  echo "Detected WSL environment"
fi

# Stow the dotfiles
PACKDIR="$SCRIPT_DIR/../packages"
for package in $(ls "$PACKDIR"); do
  # Check if package should be skipped
  if [ "$OS" = "linux" ]; then
    if [[ " $IGNORE_ON_LINUX " =~ " $package " ]]; then
      echo "Skipping $package on Linux..."
      continue
    fi
    if [ "$WSL" -eq 1 ] && [[ " $IGNORE_ON_WSL " =~ " $package " ]]; then
      echo "Skipping $package on WSL..."
      continue
    fi
  elif [ "$OS" = "macos" ]; then
    if [[ " $IGNORE_ON_MACOS " =~ " $package " ]]; then
      echo "Skipping $package on macOS..."
      continue
    fi
  fi

  if [ "$package" = "git" ]; then
    if [ "$action" == "--unstow" ]; then
      stow -D -v -d "$PACKDIR" -t "$HOME" "$package" "--ignore=.gitconfig.wsl"
    else
      stow -R -v -d "$PACKDIR" -t "$HOME" "$package" "--ignore=.gitconfig.wsl"
    fi
    continue
  fi

  if [ "$action" == "--unstow" ]; then
    stow -D -v -d "$PACKDIR" -t "$HOME" "$package"
  else
    stow -R -v -d "$PACKDIR" -t "$HOME" "$package"
  fi
 done

if [ "$WSL" -eq 1 ]; then
  if [ "$action" == "--unstow" ]; then
    stow -D -v -d "$PACKDIR" -t "$HOME" git-wsl
  else
    stow -R -v -d "$PACKDIR" -t "$HOME" git-wsl
  fi
fi

