#!/bin/bash
set -e

echo "Installing dotfiles..."

DRY_RUN=0
for arg in "$@"; do
  if [ "$arg" = "--dry-run" ]; then
    DRY_RUN=1
  fi
done

# Check for legacy .dotfiles (migration safeguard)
if [ -e "$HOME/.dotfiles" ] && [ "$(pwd)" != "$HOME/.dotfiles" ]; then
    echo "⚠️  Detected '$HOME/.dotfiles'."
    echo "If you are migrating from the old structure, please ensure you have 'unstowed' the old links first."
    echo "Existing symlinks pointing to ~/.dotfiles will cause conflicts."
    read -p "Have you resolved potential conflicts? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Aborting installation."
        exit 1
    fi
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/lib/os.sh"

detect_pkg_manager() {
  if command -v apt &> /dev/null; then
    echo "apt"
  elif command -v pacman &> /dev/null; then
    echo "pacman"
  else
    echo "unknown"
  fi
}

install_packages_apt() {
  local resolved=()
  local available=()
  local missing_messages=()
  local pkg

  for pkg in "$@"; do
    case "$pkg" in
      bat)
        resolved+=("batcat")
        ;;
      openssh)
        resolved+=("openssh-client" "openssh-server")
        ;;
      jj)
        missing_messages+=("Skipping jj: not available via apt (use cargo-binstall jj-cli or Linuxbrew).")
        ;;
      *)
        resolved+=("$pkg")
        ;;
    esac
  done

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] apt update"
    echo "[dry-run] apt install -y ${resolved[*]}"
    if [ "${#missing_messages[@]}" -gt 0 ]; then
      printf '%s\n' "${missing_messages[@]}"
    fi
    return 0
  fi

  sudo apt update

  for pkg in "${resolved[@]}"; do
    if apt-cache show "$pkg" >/dev/null 2>&1; then
      available+=("$pkg")
    else
      missing_messages+=("Skipping $pkg: not available via apt.")
    fi
  done

  if [ "${#available[@]}" -gt 0 ]; then
    sudo apt install -y "${available[@]}"
  fi

  if [ "${#missing_messages[@]}" -gt 0 ]; then
    printf '%s\n' "${missing_messages[@]}"
  fi
}

install_packages_pacman() {
  local resolved=()
  local pkg

  for pkg in "$@"; do
    case "$pkg" in
      gh)
        resolved+=("github-cli")
        ;;
      jj)
        resolved+=("jujutsu")
        ;;
      *)
        resolved+=("$pkg")
        ;;
    esac
  done

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] pacman -Syu --needed --noconfirm ${resolved[*]}"
    return 0
  fi

  sudo pacman -Syu --needed --noconfirm "${resolved[@]}"
}

OS="$(detect_os)"
echo "Detected OS: $OS"

if [ "$OS" = "linux" ]; then
  PKG_MANAGER="$(detect_pkg_manager)"
  PACKAGES_LINUX_COMMON=(
    stow
    git
    zsh
    tmux
    ripgrep
    fzf
    bat
    eza
    delta
    lazygit
    gh
    jj
    htop
    openssh
  )

  if [ "$PKG_MANAGER" = "apt" ]; then
    echo "Using apt..."
    install_packages_apt "${PACKAGES_LINUX_COMMON[@]}"

    # Install Neovim (AppImage for latest version)
    # LazyVim requires Neovim >= 0.11.2, but apt has older versions
    if ! command -v nvim &>/dev/null || [ "$(nvim --version 2>/dev/null | head -1 | grep -oP 'v0\.\K[0-9]+')" -lt 11 ]; then
      echo "Installing latest Neovim via AppImage..."

      if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] apt remove -y neovim"
        echo "[dry-run] fetch latest Neovim release"
        echo "[dry-run] download and install AppImage to /opt/nvim/nvim"
      else
        # Remove old neovim if installed via apt
        sudo apt remove -y neovim 2>/dev/null || true

        # Get latest Neovim version from GitHub API
        echo "Fetching latest Neovim version..."
        NVIM_VERSION=$(curl -s https://api.github.com/repos/neovim/neovim/releases/latest | grep -oP '"tag_name": "\K[^"]+')

        if [ -z "$NVIM_VERSION" ]; then
          echo "Failed to fetch latest version, using v0.11.5 as fallback"
          NVIM_VERSION="v0.11.5"
        fi

        # Detect architecture
        ARCH=$(uname -m)
        if [ "$ARCH" = "x86_64" ]; then
          NVIM_URL="https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}/nvim-linux-x86_64.appimage"
        elif [ "$ARCH" = "aarch64" ]; then
          NVIM_URL="https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}/nvim-linux-arm64.appimage"
        else
          echo "Unsupported architecture: $ARCH"
          exit 1
        fi

        echo "Downloading Neovim ${NVIM_VERSION}..."

        # Download Neovim AppImage
        curl -Lo nvim.appimage "$NVIM_URL"
        chmod u+x nvim.appimage

        # Move to a standard location
        sudo mkdir -p /opt/nvim
        sudo mv nvim.appimage /opt/nvim/nvim

        # Create symlink in PATH
        sudo ln -sf /opt/nvim/nvim /usr/local/bin/nvim
      fi

      echo "Neovim installed successfully!"
    else
      echo "Neovim is already installed and meets version requirements."
    fi

    # Install starship
    if ! command -v starship &>/dev/null; then
      if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] install starship"
      else
        echo "Installing starship..."
        curl -sS https://starship.rs/install.sh | sh -s -- -y
      fi
    fi

    # Install zoxide
    if ! command -v zoxide &>/dev/null; then
      if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] install zoxide"
      else
        echo "Installing zoxide..."
        curl -sS https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | bash
      fi
    fi
  elif [ "$PKG_MANAGER" = "pacman" ]; then
    echo "Using pacman..."
    install_packages_pacman "${PACKAGES_LINUX_COMMON[@]}" neovim
  else
    echo "No supported package manager found. Please install dependencies manually."
  fi
elif [ "$OS" = "macos" ]; then
  ### brew (macOS) ###
  if ! command -v brew &> /dev/null; then
    echo "Homebrew not found. Installing..."
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "[dry-run] install Homebrew"
    else
      /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi
  fi

  echo "Using brew..."
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] brew install npm zip git stow"
    echo "[dry-run] brew install fzf tmux zsh neovim ripgrep"
    echo "[dry-run] brew install bat eza lazygit htop delta gh jj"
    echo "[dry-run] brew install --cask karabiner-elements nikitabobko/tap/aerospace ghostty"
  else
    brew install npm zip git stow
    # Below should be downloaded through brew for me, due to the version.
    # brew install llvm@17
    brew install fzf tmux zsh neovim ripgrep

    # Other CLI tools
    brew install bat eza lazygit htop delta gh jj

    # macOS specific
    brew install --cask karabiner-elements nikitabobko/tap/aerospace ghostty
  fi
else
  echo "Unsupported OS: $OS"
  exit 1
fi

# Generate settings
if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] $SCRIPT_DIR/generate-aerospace-config.sh"
else
  "$SCRIPT_DIR/generate-aerospace-config.sh"
fi

# Stow dotfiles
if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] $SCRIPT_DIR/stow.sh"
else
  "$SCRIPT_DIR/stow.sh"
fi

# tpm
if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm"
  else
    echo "Installing TPM..."
    git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
  fi
fi

# Set shell
current_shell=$(basename "$SHELL")
if [ "$current_shell" != "zsh" ]; then
  zsh_path=$(which zsh)
  if [ -n "$zsh_path" ]; then
    # Ensure zsh is in /etc/shells (required for chsh)
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "[dry-run] ensure $zsh_path in /etc/shells"
    else
      if ! grep -q "^$zsh_path$" /etc/shells; then
        echo "Adding $zsh_path to /etc/shells..."
        echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
      fi
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
      echo "[dry-run] change shell to zsh for $USER"
    else
      echo "Changing shell to zsh..."
      echo "You may be prompted for your password."
      sudo chsh -s "$zsh_path" "$USER"
    fi
  fi
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo "Dry run complete."
else
  echo "Installation complete."
fi
