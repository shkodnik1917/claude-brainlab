#!/usr/bin/env bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TEST_ROOT="$(mktemp -d)"
trap 'rm -rf "$TEST_ROOT"' EXIT
TEST_PYTHON="$(command -v python3)"
TEST_BASH="$(command -v bash)"
TEST_RSYNC="$(command -v rsync || true)"

check_merge() {
  local mode="$1"
  local fixture="$TEST_ROOT/$mode/repo"
  local target="$TEST_ROOT/$mode/claude"
  local tools="$TEST_ROOT/$mode/bin"
  local tool

  mkdir -p "$fixture/install" "$fixture/skills/managed/references" "$tools" \
    "$target/skills/personal" "$target/skills/managed"
  cp "$REPO_ROOT/install/setup.sh" "$fixture/install/setup.sh"
  : > "$fixture/CLAUDE.md"
  printf '{}\n' > "$fixture/settings.json.template"
  printf '{}\n' > "$fixture/obsidian-projects.example.json"
  printf 'PYTHON_BIN="%s"\n' "$TEST_PYTHON" > "$fixture/.env"
  printf 'new managed skill version 2\n' > "$fixture/skills/managed/SKILL.md"
  printf 'new resource\n' > "$fixture/skills/managed/references/guide.md"
  printf 'hidden resource\n' > "$fixture/skills/managed/.resource"
  printf 'old managed skill\n' > "$target/skills/managed/SKILL.md"
  printf 'personal skill\n' > "$target/skills/personal/SKILL.md"
  printf 'personal supplement\n' > "$target/skills/managed/personal.md"
  printf 'personal hidden file\n' > "$target/skills/.personal"
  printf 'Personal instructions\n' > "$target/CLAUDE.md"

  # Exercise the actual installer with a PATH that cannot find rsync in the
  # fallback case. No real client configuration or credentials are loaded.
  for tool in dirname date mkdir cp rm mktemp grep; do
    ln -s "$(command -v "$tool")" "$tools/$tool"
  done
  if [[ "$mode" == "rsync" ]]; then
    ln -s "$TEST_RSYNC" "$tools/rsync"
  fi
  env -i PATH="$tools" TMPDIR="$TEST_ROOT" CLAUDE_HOME="$target" \
    "$TEST_BASH" "$fixture/install/setup.sh" > "$TEST_ROOT/$mode.log"

  "$TEST_PYTHON" - "$target" <<'PY'
from pathlib import Path
import sys

target = Path(sys.argv[1])
expected = {
    "skills/personal/SKILL.md": "personal skill\n",
    "skills/managed/personal.md": "personal supplement\n",
    "skills/.personal": "personal hidden file\n",
    "skills/managed/SKILL.md": "new managed skill version 2\n",
    "skills/managed/references/guide.md": "new resource\n",
    "skills/managed/.resource": "hidden resource\n",
}
for relative, text in expected.items():
    path = target / relative
    assert path.is_file(), f"installer lost or misplaced {relative}"
    assert path.read_text() == text, f"unexpected contents in {relative}"
backups = list((target / ".claude-brainlab-backups").glob("*/skills/managed/SKILL.md"))
assert len(backups) == 1, "missing pre-update backup"
assert backups[0].read_text() == "old managed skill\n"
PY
  echo "$mode component merge passed"

  printf 'Created after install\n' > "$target/skills/personal/after.md"
  CLAUDE_HOME="$target" "$TEST_BASH" "$REPO_ROOT/install/uninstall.sh" <<< y
  [[ "$(cat "$target/skills/managed/SKILL.md")" == "old managed skill" ]]
  [[ "$(cat "$target/CLAUDE.md")" == "Personal instructions" ]]
  [[ ! -e "$target/CLAUDE.brainlab.md" && ! -e "$target/settings.json" ]]
  preserved=("$target"/.claude-brainlab-before-rollback.*/)
  [[ "$(cat "${preserved[0]}/skills/personal/after.md")" == "Created after install" ]]
  echo "$mode rollback passed"
}

check_merge fallback
if [[ -n "$TEST_RSYNC" ]]; then
  check_merge rsync
else
  echo "rsync component merge skipped: rsync is not installed"
fi

fresh_target="$TEST_ROOT/fresh-profile"
CLAUDE_CONFIG_DIR="$fresh_target" "$TEST_BASH" "$TEST_ROOT/fallback/repo/install/setup.sh" >/dev/null
[[ -f "$fresh_target/CLAUDE.md" && -f "$fresh_target/settings.json" ]]
CLAUDE_CONFIG_DIR="$fresh_target/" "$TEST_BASH" "$REPO_ROOT/install/uninstall.sh" <<< y
[[ ! -e "$fresh_target/CLAUDE.md" && ! -e "$fresh_target/settings.json" && ! -e "$fresh_target/skills" ]]
echo "fresh profile rollback passed"

linked_target="$TEST_ROOT/linked-profile"
mkdir -p "$linked_target" "$TEST_ROOT/external-skills"
ln -s "$TEST_ROOT/external-skills" "$linked_target/skills"
if CLAUDE_CONFIG_DIR="$linked_target" "$TEST_BASH" "$TEST_ROOT/fallback/repo/install/setup.sh" >/dev/null 2>&1; then
  echo "installer accepted a linked component" >&2
  exit 1
fi
[[ ! -e "$linked_target/.claude-brainlab-backups" && ! -e "$TEST_ROOT/external-skills/managed" ]]
echo "linked component rejected before installation"
