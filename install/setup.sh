#!/usr/bin/env bash
# setup.sh — backup-aware installer for claude-brainlab.
#
# Copies skills/, commands/, agents/, hooks/, scripts/, rules/, config/, autoresearch/, CLAUDE.md
# into ~/.claude/. Existing user files that differ are backed up first to a
# timestamped folder. Renders settings.json from settings.json.template using
# values from .env.
#
# Run AFTER bash install/bootstrap.sh.
#
# Usage:
#   bash install/setup.sh           # install/update
#   bash install/setup.sh --dry-run # show what would change

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLAUDE_HOME="${CLAUDE_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"
[[ "$CLAUDE_HOME" == /* ]] || CLAUDE_HOME="$PWD/$CLAUDE_HOME"
CLAUDE_HOME="${CLAUDE_HOME%/}"
[[ -n "$CLAUDE_HOME" ]] || { echo "Choose a profile directory other than /." >&2; exit 1; }
ENV_FILE="$REPO_ROOT/.env"
TEMPLATE="$REPO_ROOT/settings.json.template"
TS="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="$CLAUDE_HOME/.claude-brainlab-backups"
BACKUP_DIR="$BACKUP_ROOT/$TS"
MANIFEST="$CLAUDE_HOME/.claude-brainlab-manifest.txt"

DRY_RUN=0
if [[ "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=1
  echo "[dry-run] Showing planned changes only."
fi

COMPONENTS=(skills commands agents hooks scripts rules config autoresearch)
MANAGED_PATHS=()
for name in "${COMPONENTS[@]}" CLAUDE.md CLAUDE.brainlab.md settings.json \
  .claude-brainlab-manifest.txt .claude-brainlab-backups; do
  if [[ -L "$CLAUDE_HOME/$name" ]]; then
    echo "Cannot install over a linked profile path: $CLAUDE_HOME/$name" >&2
    exit 1
  fi
done

run() {
  if (( DRY_RUN )); then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

if (( ! DRY_RUN )); then
  if [[ -f "$ENV_FILE" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
  elif [[ "${BRAINLAB_SETUP_USE_DEFAULTS:-0}" != 1 ]]; then
    echo "ERROR: .env not found. Run install/bootstrap.sh first." >&2
    exit 1
  fi
  "${PYTHON_BIN:-python3}" - "$TEMPLATE" "$CLAUDE_HOME/settings.json" <<'PYEOF'
import json
from pathlib import Path
import sys

template, current = map(Path, sys.argv[1:])
for path in [template, *([current] if current.exists() else [])]:
    try:
        with path.open(encoding="utf-8") as handle:
            if not isinstance(json.load(handle), dict):
                raise ValueError("expected a JSON object")
    except (OSError, ValueError) as error:
        raise SystemExit(f"Cannot read settings at {path}: {error}")
PYEOF
  mkdir -p -- "$BACKUP_ROOT"
  backup_number=0
  while [[ -e "$BACKUP_DIR" ]]; do
    backup_number=$((backup_number + 1))
    printf -v BACKUP_DIR '%s/%s-%06d' "$BACKUP_ROOT" "$TS" "$backup_number"
  done
  mkdir -- "$BACKUP_DIR"
fi

backup_if_exists() {
  local target="$1" rel
  rel="${target#$CLAUDE_HOME/}"
  if [[ -e "$target" ]]; then
    local dest="$BACKUP_DIR/$rel"
    run mkdir -p -- "$(dirname "$dest")"
    run cp -Rp -- "$target" "$dest"
    MANAGED_PATHS+=("backup $rel")
  else
    MANAGED_PATHS+=("create $rel")
  fi
}

# ── Components to install ──

echo "→ Installing claude-brainlab into $CLAUDE_HOME"
echo "  Backups will go to: $BACKUP_DIR"
echo

for c in "${COMPONENTS[@]}"; do
  src="$REPO_ROOT/$c"
  dst="$CLAUDE_HOME/$c"
  if [[ ! -d "$src" ]]; then
    echo "  [skip] $c (not in repo)"
    continue
  fi
  echo "  ↪ $c"
  backup_if_exists "$dst"
  # Use rsync so we merge instead of clobber.
  if command -v rsync >/dev/null 2>&1; then
    run rsync -a -- "$src/" "$dst/"
  else
    run mkdir -p -- "$dst"
    run cp -R -- "$src/." "$dst/"
  fi
done

# ── Substitute placeholders in installed text files ──
# Skills/scripts contain ${OBSIDIAN_VAULT}, ${VAULT_NAME}, ${UNPAYWALL_EMAIL}
# placeholders. Markdown is read literally by the agent, not by a shell, so we
# must expand these to real values at install time. Use the values from .env.
echo "  ↪ expanding placeholders in installed files"
if (( ! DRY_RUN )); then
  export CLAUDE_HOME
  "${PYTHON_BIN:-python3}" - "$REPO_ROOT" "$BACKUP_DIR" <<'PYEOF'
import hashlib, os, pathlib, re, sys
home = pathlib.Path(os.environ["CLAUDE_HOME"])
repo = pathlib.Path(sys.argv[1])
roots = ["skills", "commands", "agents", "hooks", "scripts", "rules"]
exts = {".md", ".py", ".sh", ".js", ".json", ".yaml", ".yml", ".txt"}
keys = ["OBSIDIAN_VAULT", "VAULT_NAME", "UNPAYWALL_EMAIL", "USER_EMAIL",
        "PAPERS_ROOT", "PROJECTS_ROOT", "STAFF_ROOT", "PYTHON_BIN"]
subs = {k: os.environ.get(k, "") for k in keys}
pattern = re.compile(r"\$\{([A-Z_][A-Z0-9_]*)\}")
def rep(m):
    v = subs.get(m.group(1))
    return v if v else m.group(0)
n_files = n_subs = 0
for root in roots:
    for source in (repo / root).rglob("*"):
        if not source.is_file(): continue
        p = home / source.relative_to(repo)
        if not p.is_file() or p.suffix not in exts: continue
        try:
            text = p.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        new, k = pattern.subn(rep, text)
        if k:
            p.write_text(new, encoding="utf-8")
            n_files += 1
            n_subs  += k
print(f"    {n_files} files, {n_subs} substitutions")

# Claude loads this subdirectory as rules. Remove only the two shipped
# versions and only if this run snapshotted the installed rules directory.
retired_rules = {
    "experiment-reproducibility.md": "b15be4237843e6a484153cae8e542639ec0e854f944e13638637c9516164cb3c",
    "ssh-servers.md": "21b3ffe90cda22d05d729647cd7463718a1aa67d0f5dff045287388e65d871ba",
}
old_rules = home / "rules/disabled"
backup_rules = pathlib.Path(sys.argv[2]) / "rules/disabled"
if not old_rules.is_symlink():
    for name, digest in retired_rules.items():
        path = old_rules / name
        if (backup_rules / name).is_file() and path.is_file() and not path.is_symlink():
            if hashlib.sha256(path.read_bytes()).hexdigest() == digest:
                path.unlink()
                print(f"    Retired rules/disabled/{name}")
PYEOF
fi

# ── CLAUDE.md ──
has_brainlab_import() {
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == '@CLAUDE.brainlab.md' || "$line" == '@./CLAUDE.brainlab.md' ]]; then
      return 0
    fi
  done < "$1"
  return 1
}

RULES_DST="$CLAUDE_HOME/CLAUDE.md"
RULES_SIDECAR="$CLAUDE_HOME/CLAUDE.brainlab.md"
echo "  ↪ CLAUDE.brainlab.md"
backup_if_exists "$RULES_SIDECAR"
run cp -- "$REPO_ROOT/CLAUDE.md" "$RULES_SIDECAR"
if [[ -f "$RULES_DST" ]]; then
  if ! has_brainlab_import "$RULES_DST"; then
    backup_if_exists "$RULES_DST"
    if (( DRY_RUN )); then
      echo "  [dry-run] Add @CLAUDE.brainlab.md to $RULES_DST"
    else
      printf '\n\n%s\n' '@CLAUDE.brainlab.md' >> "$RULES_DST"
    fi
  fi
else
  echo "  ↪ CLAUDE.md"
  backup_if_exists "$RULES_DST"
  if (( ! DRY_RUN )); then
    printf '@CLAUDE.brainlab.md\n' > "$RULES_DST"
  fi
fi

# ── settings.json (render from template) ──
SETTINGS_DST="$CLAUDE_HOME/settings.json"
echo "  ↪ settings.json"
backup_if_exists "$SETTINGS_DST"

# Render template with envsubst-like substitution. Uses python because
# envsubst is not installed everywhere.
if (( ! DRY_RUN )); then
  "${PYTHON_BIN:-python3}" - "$TEMPLATE" "$SETTINGS_DST" <<'PYEOF'
import json, os, pathlib, re, shlex, sys, tempfile
src, dst = sys.argv[1], sys.argv[2]
home = pathlib.Path(dst).parent
default_profile = home == pathlib.Path.home() / ".claude"
variables = dict(os.environ, CLAUDE_HOME=str(home))
variables["PYTHON_BIN"] = variables.get("PYTHON_BIN") or "python3"
with open(src) as f:
    data = json.load(f)
pattern = re.compile(r"\$\{([A-Z_][A-Z0-9_]*)\}")
def substitute(obj):
    if isinstance(obj, dict):
        rendered = {k: substitute(v) for k, v in obj.items() if not k.startswith("_")}
        command = obj.get("command")
        if obj.get("type") == "command" and isinstance(command, str):
            rendered["command"] = shlex.join([substitute(arg) for arg in shlex.split(command)])
        return rendered
    if isinstance(obj, list):
        return [substitute(x) for x in obj]
    if isinstance(obj, str):
        obj = obj.replace("${HOME}/.claude/", "${CLAUDE_HOME}/")
        return pattern.sub(lambda m: variables.get(m.group(1), m.group(0)), obj)
    return obj

def uses_previous_command(previous, current):
    """Recognize only generated commands from the previous installer."""
    if "command" not in previous or "command" not in current:
        return False
    if {**previous, "command": current["command"]} != current:
        return False
    parts = shlex.split(current["command"])
    if len(parts) != 2:
        return False
    interpreter, path = parts
    try:
        relative = pathlib.Path(path).relative_to(home)
    except ValueError:
        return False
    old_path = pathlib.Path.home() / ".claude" / relative
    if interpreter == "node":
        old_script = (
            "const{execSync}=require('child_process'),p=require('path'),h=require('os').homedir();"
            f'execSync(\\"node \\"+p.join(h,\'.claude/{relative.as_posix()}\'),{{stdio:\'inherit\'}})'
        )
        return previous["command"] == f'node -e "{old_script}"'
    return previous["command"] == f"{interpreter} {old_path}"

data = substitute(data)
if default_profile:
    # Even the default path becomes a separate account store when the CLI
    # inherits an explicit CLAUDE_CONFIG_DIR.
    data.get("env", {}).pop("CLAUDE_CONFIG_DIR", None)
# Drop zotero MCP entry if no API key was provided.
if not os.environ.get("ZOTERO_API_KEY"):
    data.get("mcpServers", {}).pop("zotero", None)
elif "zotero" in data.get("mcpServers", {}):
    # Inspect the installed uv runtime without importing its models. The shared
    # adapter uses these upstream APIs; older runtimes keep their original CLI.
    runtime = pathlib.Path.home() / ".local/share/uv/tools/zotero-mcp-server"
    interpreter = runtime / "bin/python"
    adapter = pathlib.Path(dst).parent / "scripts/zotero_shared.py"
    required = {
        "zotero_mcp/cli.py": ("def _warmup_reranker_in_background(",),
        "zotero_mcp/client.py": ("_active_library_override",),
        "zotero_mcp/toolsets.py": ("def apply_toolsets(",),
        "fastmcp/server/http.py": ("class FastMCPStreamableHTTPSessionManager(",),
        "mcp/server/streamable_http_manager.py": (
            "session_idle_timeout", "_server_instances", "_session_owners"),
    }
    def supports_shared(site):
        for relative, names in required.items():
            path = site / relative
            if not path.is_file():
                return False
            if not all(name in path.read_text(encoding="utf-8") for name in names):
                return False
        return True
    if (interpreter.is_file() and os.access(interpreter, os.X_OK) and adapter.is_file()
            and any(supports_shared(site) for site in runtime.glob("lib/python*/site-packages"))):
        data["mcpServers"]["zotero"]["command"] = str(interpreter)
        data["mcpServers"]["zotero"]["args"] = [str(adapter), "serve"]
        print("  Zotero: shared runtime; independent client sessions")
    else:
        print("  Zotero: existing CLI kept (shared runtime prerequisites not found)")
# Shared MCP entries are all-or-nothing so incomplete credentials never leave
# unusable clients or unresolved secret placeholders in settings.json.
data.get("mcpServers", {}).pop("lab-knowledge", None)  # служба снята 07-10-2026; убрать у прежних установок
if not (os.environ.get("PLANE_API_KEY") and os.environ.get("PLANE_WORKSPACE_SLUG")):
    data.get("mcpServers", {}).pop("plane", None)
elif not os.environ.get("PLANE_BASE_URL"):
    data["mcpServers"]["plane"].get("env", {}).pop("PLANE_BASE_URL", None)
# The template does not own everything in settings.json. 18-10-2026 a re-render dropped
# enabledPlugins and extraKnownMarketplaces, which silently switched off every plugin,
# context compaction included. Keys the template does not know are carried over, and the
# plugin maps are merged with the installed choice winning.
if os.path.exists(dst):
    with open(dst) as f:
        previous = json.load(f)
    if not isinstance(previous, dict):
        raise SystemExit(f"Cannot merge {dst}: expected a JSON object")
    if isinstance(previous.get("mcpServers"), dict):
        managed_servers = {"lab-knowledge", "plane", "zotero"}
        servers = data.setdefault("mcpServers", {})
        servers.update({name: config for name, config in previous["mcpServers"].items()
                        if name not in managed_servers})
    if isinstance(previous.get("hooks"), dict):
        hooks = previous["hooks"]
        for event, managed_groups in data.get("hooks", {}).items():
            groups = hooks.setdefault(event, [])
            for managed_group in managed_groups:
                matcher = managed_group.get("matcher", "*")
                matching_groups = [group for group in groups if group.get("matcher", "*") == matcher]
                if not matching_groups:
                    groups.append(managed_group)
                    continue
                for group in matching_groups:
                    group["hooks"] = [
                        hook for hook in group.get("hooks", [])
                        if not any(uses_previous_command(hook, managed) for managed in managed_group["hooks"])
                    ]
                existing = [hook for group in matching_groups for hook in group.get("hooks", [])]
                updated = matching_groups[0].setdefault("hooks", [])
                updated.extend(hook for hook in managed_group["hooks"] if hook not in existing)
        data["hooks"] = hooks
    for key, value in previous.items():
        if key not in data:
            data[key] = value
    for key in ("enabledPlugins", "extraKnownMarketplaces"):
        if isinstance(previous.get(key), dict):
            data[key] = {**data.get(key, {}), **previous[key]}
    # Keep user environment overrides. Move a previously generated editor
    # path when the default installer location has changed.
    if isinstance(previous.get("env"), dict):
        defaults = data.get("env", {})
        data["env"] = {**defaults, **previous["env"]}
        if "CLAUDE_CONFIG_DIR" in defaults:
            data["env"]["CLAUDE_CONFIG_DIR"] = defaults["CLAUDE_CONFIG_DIR"]
        elif default_profile and data["env"].get("CLAUDE_CONFIG_DIR") in (str(home), "${CLAUDE_HOME}"):
            del data["env"]["CLAUDE_CONFIG_DIR"]
        legacy_editor = str(pathlib.Path.home() / ".claude/scripts/editor.sh")
        if "EDITOR" in defaults and previous["env"].get("EDITOR") in (
            legacy_editor, "${CLAUDE_HOME}/scripts/editor.sh"
        ):
            data["env"]["EDITOR"] = defaults["EDITOR"]
    old_status = previous.get("statusLine")
    if isinstance(old_status, dict) and "statusLine" in data:
        if not uses_previous_command(old_status, data["statusLine"]):
            data["statusLine"] = old_status
with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=home, delete=False) as f:
    pending = f.name
    try:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
        f.close()
        os.replace(pending, dst)
    finally:
        if os.path.exists(pending):
            os.unlink(pending)
print(f"  rendered {dst}")
PYEOF
fi

# ── OpenRouter key for the recording hook ──
# Jev (the Stop hook) asks a cheap model whether the turn produced something the laboratory
# should keep. With no key it gives up silently on every turn, which is the same as having
# no hook at all. The key goes in a 0600 file, never in settings.json: that file is read by
# eye, pasted into issues and copied between machines. The hook looks for the key in
# the key file, then the environment, then the macOS keychain.
if (( ! DRY_RUN )) && [[ -n "${OPENROUTER_API_KEY:-}" && -f "$ENV_FILE" ]]; then
  if [[ "$CLAUDE_HOME" == "${HOME:-}/.claude" ]]; then
    KEY_FILE="$HOME/.config/brainlab/openrouter-key"
    mkdir -p "$(dirname "$KEY_FILE")"
    (umask 077; printf '%s' "$OPENROUTER_API_KEY" > "$KEY_FILE")
    chmod 600 "$KEY_FILE"
    echo "  ↪ $KEY_FILE (chmod 600)"
  else
    echo "  Jev: using the existing credential lookup for this profile."
  fi
fi

# ── Manifest ──
if (( ! DRY_RUN )); then
  {
    echo "# claude-brainlab install manifest — ${BACKUP_DIR##*/}"
    printf '%s\n' "${MANAGED_PATHS[@]}"
  } > "$MANIFEST"
fi

echo
echo "✓ Done."
[[ -d "$BACKUP_DIR" ]] && echo "  Old files backed up at: $BACKUP_DIR"
echo "  Restart Claude Code to pick up new settings."
echo
echo "Optional next steps:"
echo "  • Install MemPalace:  pip install mempalace && mempalace init"
echo "  • To uninstall: bash install/uninstall.sh"
