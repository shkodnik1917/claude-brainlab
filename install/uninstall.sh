#!/usr/bin/env bash
# Restore the snapshot from the last successful setup.sh run.

set -euo pipefail

CLAUDE_HOME="${CLAUDE_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"
[[ "$CLAUDE_HOME" == /* ]] || CLAUDE_HOME="$PWD/$CLAUDE_HOME"
CLAUDE_HOME="${CLAUDE_HOME%/}"
[[ -n "$CLAUDE_HOME" ]] || { echo "Choose a profile directory other than /." >&2; exit 1; }
MANIFEST="$CLAUDE_HOME/.claude-brainlab-manifest.txt"

if [[ ! -f "$MANIFEST" ]]; then
  echo "No installation manifest at $MANIFEST."
  exit 0
fi

IFS= read -r header < "$MANIFEST"
snapshot="${header##* }"
if [[ ! "$snapshot" =~ ^[0-9]{8}-[0-9]{6}(-[0-9]+)?$ ]]; then
  echo "Cannot identify a backup snapshot from $MANIFEST." >&2
  exit 1
fi
BACKUP_DIR="$CLAUDE_HOME/.claude-brainlab-backups/$snapshot"
if [[ ! -d "$BACKUP_DIR" ]]; then
  echo "Backup snapshot not found: $BACKUP_DIR" >&2
  exit 1
fi

echo "Restore $BACKUP_DIR and save the current state of affected paths."
read -r -p "Continue? [y/N]: " answer
case "$answer" in y|Y) ;; *) echo "Aborted."; exit 0 ;; esac

PRESERVED="$(mktemp -d "$CLAUDE_HOME/.claude-brainlab-before-rollback.XXXXXX")"
echo "Current state will be saved at $PRESERVED."
mkdir "$PRESERVED/restore"

managed=(skills commands agents hooks scripts rules autoresearch config settings.json CLAUDE.md CLAUDE.brainlab.md)
targets=()
for name in "${managed[@]}"; do
  prior="$BACKUP_DIR/$name"
  target="$CLAUDE_HOME/$name"
  if grep -Fxq -- "backup $name" "$MANIFEST" && [[ ! -e "$prior" && ! -L "$prior" ]]; then
    echo "Missing required backup: $prior" >&2
    exit 1
  fi
  if [[ -e "$prior" || -L "$prior" ]]; then
    cp -a -- "$prior" "$PRESERVED/restore/$name"
  elif ! grep -Fxq -- "create $name" "$MANIFEST" && ! grep -Fxq -- "$target" "$MANIFEST"; then
    continue
  fi
  targets+=("$name")
done

for name in "${targets[@]}"; do
  target="$CLAUDE_HOME/$name"
  restored="$PRESERVED/restore/$name"
  if [[ -e "$target" || -L "$target" ]]; then
    mv -- "$target" "$PRESERVED/$name"
  fi
  if [[ -e "$restored" || -L "$restored" ]]; then
    mv -- "$restored" "$target"
  fi
done
rmdir "$PRESERVED/restore"
mv -- "$MANIFEST" "$PRESERVED/"
echo "Rolled back. The previous installation remains in $PRESERVED."
