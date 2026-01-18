#!/bin/bash

# Detect the current OS and normalize its name.
# Returns: macos | linux

is_wsl() {
  if [ -f /proc/version ]; then
    grep -qi microsoft /proc/version
    return $?
  fi

  return 1
}

detect_os() {
  local uname_out
  uname_out="$(uname -s)"

  case "$uname_out" in
    Darwin)
      echo "macos"
      ;;
    Linux)
      echo "linux"
      ;;
    *)
      echo "unknown"
      ;;
  esac
}
