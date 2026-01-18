#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PUBLIC_REPO="${PUBLIC_REPO:-}"
PUBLIC_BRANCH="${PUBLIC_BRANCH:-public}"
PUBLIC_TOKEN="${PUBLIC_TOKEN:-}"
VERSION="${VERSION:-}"
SUMMARY_EN="${SUMMARY_EN:-}"
SUMMARY_JA="${SUMMARY_JA:-}"

if [ -z "$PUBLIC_REPO" ]; then
  echo "PUBLIC_REPO is not set (expected owner/repo)."
  exit 1
fi

if [ -z "$PUBLIC_TOKEN" ]; then
  echo "PUBLIC_TOKEN is not set. Add a token with push access to $PUBLIC_REPO."
  exit 1
fi

if [ -z "$VERSION" ]; then
  echo "VERSION is not set (expected vYYYY.MM.DD)."
  exit 1
fi

if [ -z "$SUMMARY_EN" ] || [ -z "$SUMMARY_JA" ]; then
  echo "SUMMARY_EN and SUMMARY_JA are required."
  exit 1
fi

VERSION_DATE="${VERSION#v}"
VERSION_DATE="${VERSION_DATE//./-}"

WORKDIR="$(mktemp -d)"
cleanup() {
  rm -rf "$WORKDIR"
}
trap cleanup EXIT

copy_dir() {
  local source="$1"
  local dest="$2"

  rsync -a --delete \
    --exclude '.DS_Store' \
    --exclude '.git' \
    --exclude '.private/' \
    --exclude '**/.private/**' \
    --exclude '*.local*' \
    --exclude '*.private*' \
    --exclude '*.secret*' \
    --exclude '*.key*' \
    --exclude '*.token*' \
    "$source" \
    "$dest"
}

REMOTE_URL="https://x-access-token:${PUBLIC_TOKEN}@github.com/${PUBLIC_REPO}.git"
REPO_DIR="$WORKDIR/repo"
SNAPSHOT_DIR="$WORKDIR/snapshot"

if git ls-remote --heads "$REMOTE_URL" "$PUBLIC_BRANCH" 2>/dev/null | grep -q .; then
  git clone --branch "$PUBLIC_BRANCH" --single-branch "$REMOTE_URL" "$REPO_DIR" >/dev/null
else
  git init -q "$REPO_DIR"
  git -C "$REPO_DIR" checkout -b "$PUBLIC_BRANCH" >/dev/null 2>&1
  git -C "$REPO_DIR" remote add origin "$REMOTE_URL"
fi

mkdir -p "$SNAPSHOT_DIR/packages" "$SNAPSHOT_DIR/scripts"
copy_dir "$ROOT_DIR/packages/" "$SNAPSHOT_DIR/packages/"
copy_dir "$ROOT_DIR/scripts/" "$SNAPSHOT_DIR/scripts/"

cat <<'EOF' > "$SNAPSHOT_DIR/README.md"
# dotfiles (public)

Public snapshot of dotfiles. Private and local settings are excluded.

## Install

```bash
git clone https://github.com/nanana37/dotfiles-public.git
cd dotfiles-public
chmod +x scripts/install.sh
./scripts/install.sh
```

## Notes

- Generated from a private source repository.
- Files matching `.private/` and `*.local` are excluded.
EOF

copy_dir "$SNAPSHOT_DIR/" "$REPO_DIR/"

CHANGELOG_PATH="$REPO_DIR/CHANGELOG.md"
TMP_CHANGELOG="$WORKDIR/CHANGELOG.new"

{
  echo "## ${VERSION_DATE}"
  echo "- EN: ${SUMMARY_EN}"
  echo "- JA: ${SUMMARY_JA}"
  echo
  if [ -f "$CHANGELOG_PATH" ]; then
    cat "$CHANGELOG_PATH"
  fi
} > "$TMP_CHANGELOG"

mv "$TMP_CHANGELOG" "$CHANGELOG_PATH"

if git -C "$REPO_DIR" ls-remote --tags origin "$VERSION" 2>/dev/null | grep -q .; then
  echo "Tag $VERSION already exists on remote."
  exit 1
fi

if [ -n "$(git -C "$REPO_DIR" status --porcelain)" ]; then
  git -C "$REPO_DIR" add .
  git -C "$REPO_DIR" -c user.name="Public Publisher" -c user.email="public@users.noreply.github.com" \
    commit -m "chore: publish public snapshot" >/dev/null
fi

git -C "$REPO_DIR" pull --rebase origin "$PUBLIC_BRANCH" >/dev/null 2>&1 || true

git -C "$REPO_DIR" push -u origin "$PUBLIC_BRANCH" >/dev/null

git -C "$REPO_DIR" tag "$VERSION"
git -C "$REPO_DIR" push origin "$VERSION" >/dev/null

echo "Published to $PUBLIC_REPO:$PUBLIC_BRANCH ($VERSION)"
