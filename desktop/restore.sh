#!/usr/bin/env bash
set -euo pipefail

snapshot="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if [[ ${1-} == --dry-run && $# == 1 ]]; then
  rsync -a --checksum --dry-run --itemize-changes -- "$snapshot/home/" "$HOME/"
  exit
fi
if (( $# )); then
  echo "Usage: $0 [--dry-run]" >&2
  exit 2
fi

umask 077
backup=$(mktemp -d "$HOME/.desktop-restore-backup.XXXXXX")
echo "Replaced desktop files will be saved under $backup/"
rsync -a --checksum --omit-dir-times --no-perms --no-owner --no-group \
  --backup --backup-dir="$backup" -- "$snapshot/home/" "$HOME/"
bash "$snapshot/../link.sh"

if command -v update-mime-database >/dev/null; then
  update-mime-database "$HOME/.local/share/mime"
fi
if command -v fc-cache >/dev/null; then
  fc-cache "$HOME/.local/share/fonts"
fi
