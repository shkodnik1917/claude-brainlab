#!/usr/bin/env bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TEST_ROOT="$(mktemp -d)"
trap 'rm -rf "$TEST_ROOT"' EXIT

make_fixture() {
  local fixture="$1"
  mkdir -p "$fixture/install" "$fixture/skills" "$fixture/commands" \
    "$fixture/agents" "$fixture/hooks" "$fixture/scripts" "$fixture/rules" "$fixture/config"
  cp "$REPO_ROOT/settings.json.template" "$fixture/settings.json.template"
  cp "$REPO_ROOT/install/setup.sh" "$fixture/install/setup.sh"
  : > "$fixture/CLAUDE.md"
}

make_legacy_fixture() {
  local fixture="$1"
  make_fixture "$fixture"
  cp "$REPO_ROOT/scripts/setup.sh" "$fixture/scripts/setup.sh"
}

assert_servers() {
  local settings="$1" expected="$2"
  python3 - "$settings" "$expected" <<'PY'
import json
import sys

settings_path, expected_csv = sys.argv[1:]
with open(settings_path, encoding="utf-8") as handle:
    settings = json.load(handle)

actual = sorted(settings.get("mcpServers", {}))
expected = sorted(filter(None, expected_csv.split(",")))
if actual != expected:
    raise SystemExit(f"expected MCP servers {expected}, got {actual}")
PY
}

fixture="$TEST_ROOT/full"
home="$TEST_ROOT/full-home"
make_fixture "$fixture"
printf 'version = 1\n' > "$fixture/config/llm-routes.toml"
cat > "$fixture/.env" <<'EOF'
PYTHON_BIN="python3"
ZOTERO_API_KEY="zotero-test-secret"
ZOTERO_LIBRARY_ID="123"
UNPAYWALL_EMAIL="test@example.com"
PLANE_API_KEY="plane-test-secret"
PLANE_WORKSPACE_SLUG="brain-lab"
PLANE_BASE_URL="https://plane.example.test/api"
EOF

dry_fixture="$TEST_ROOT/dry-run"
dry_home="$TEST_ROOT/dry-run-claude"
make_fixture "$dry_fixture"
printf 'printf unexpected > "%s"\n' "$TEST_ROOT/env-ran" > "$dry_fixture/.env"
CLAUDE_HOME="$dry_home" bash "$dry_fixture/install/setup.sh" --dry-run >/dev/null
test ! -e "$dry_home"
test ! -e "$TEST_ROOT/env-ran"

CLAUDE_HOME="$home" bash "$fixture/install/setup.sh" >/dev/null
assert_servers "$home/settings.json" "mempalace,plane,zotero"
cmp "$fixture/config/llm-routes.toml" "$home/config/llm-routes.toml"
test -f "$home/CLAUDE.md"
test -f "$home/CLAUDE.brainlab.md"
test "$(cat "$home/CLAUDE.md")" = '@CLAUDE.brainlab.md'
test -d "$home/.claude-brainlab-backups"
grep -Fx "create CLAUDE.md" "$home/.claude-brainlab-manifest.txt" >/dev/null
grep -Fx "create CLAUDE.brainlab.md" "$home/.claude-brainlab-manifest.txt" >/dev/null

python3 - "$home/settings.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    servers = json.load(handle)["mcpServers"]

assert "lab-knowledge" not in servers
assert servers["plane"] == {
    "command": "uvx",
    "args": ["plane-mcp-server", "stdio"],
    "env": {
        "PLANE_API_KEY": "plane-test-secret",
        "PLANE_WORKSPACE_SLUG": "brain-lab",
        "PLANE_BASE_URL": "https://plane.example.test/api",
    },
}
PY

fixture="$TEST_ROOT/upgrade"
home="$TEST_ROOT/claude with a space and 'quote'"
make_fixture "$fixture"
mkdir -p "$home/hooks"
printf 'User rules without a trailing newline' > "$home/CLAUDE.md"
printf 'Managed CLAUDE.md\n' > "$fixture/CLAUDE.md"
printf 'Keep ${OBSIDIAN_VAULT} here\n' > "$home/hooks/user-hook.sh"
cat > "$fixture/.env" <<'EOF'
PYTHON_BIN="python3"
OBSIDIAN_VAULT="fixture-vault"
ZOTERO_API_KEY="new-z"
PLANE_API_KEY="new-p"
PLANE_WORKSPACE_SLUG="updated-workspace"
EOF
cat > "$home/settings.json" <<'EOF'
{
  "hooks": {
    "PostToolUse": [{"hooks": [{"type": "command", "command": "custom-post"}]}],
    "PreToolUse": [{"matcher": "Bash|Write|Edit", "hooks": [{"type": "command", "command": "custom-pre"}]}]
  },
  "mcpServers": {
    "user-custom": {"type": "http", "url": "https://custom.example.test/mcp"},
    "plane": {"env": {"PLANE_API_KEY": "stale-plane-test"}},
    "zotero": {"env": {"ZOTERO_API_KEY": "stale-zotero-test"}},
    "lab-knowledge": {"command": "retired"}
  },
  "env": {
    "CUSTOM_VARIABLE": "keep",
    "CLAUDE_CODE_SUBAGENT_MODEL": "custom",
    "CLAUDE_CONFIG_DIR": "/old-profile"
  },
  "enabledPlugins": {"example@example": true}
}
EOF

python3 - "$home/settings.json" <<'PY'
import json
from pathlib import Path
import sys

path = Path(sys.argv[1])
settings = json.loads(path.read_text())
settings["hooks"]["PreToolUse"][0]["hooks"].append({
    "type": "command",
    "command": """node -e "const{execSync}=require('child_process'),p=require('path'),h=require('os').homedir();execSync(\\"node \\"+p.join(h,'.claude/hooks/security-guard.js'),{stdio:'inherit'})" """.strip(),
    "timeout": 5,
})
settings["hooks"]["PreToolUse"].append({
    "matcher": "Edit|Write|MultiEdit",
    "hooks": [{"type": "command", "command": f"python3 {Path.home()}/.claude/hooks/citation-validator.py", "timeout": 5}],
})
path.write_text(json.dumps(settings))
PY

for pass in first second; do
  CLAUDE_CONFIG_DIR="$home" bash "$fixture/install/setup.sh" >/dev/null
done
assert_servers "$home/settings.json" "mempalace,plane,user-custom,zotero"
python3 - "$home" <<'PY'
import json
from pathlib import Path
import shlex
import sys

home = Path(sys.argv[1])
settings = json.loads((home / "settings.json").read_text())
hooks = settings["hooks"]
assert hooks["PostToolUse"] == [{"hooks": [{"type": "command", "command": "custom-post"}]}]
commands = [shlex.split(hook["command"])
            for groups in hooks.values() for group in groups for hook in group["hooks"]]
managed = [parts[1] for parts in commands if len(parts) == 2]
assert len(managed) == len(set(managed)) == 10, managed
assert all(Path(path).is_relative_to(home) for path in managed), managed
assert len(commands) == 12, commands
assert commands.count(["custom-pre"]) == 1
assert shlex.split(settings["statusLine"]["command"]) == ["python3", str(home / "scripts/statusline.py")]
assert settings["env"]["EDITOR"] == str(home / "scripts/editor.sh")
assert settings["env"]["CUSTOM_VARIABLE"] == "keep"
assert settings["env"]["CLAUDE_CODE_SUBAGENT_MODEL"] == "custom"
assert settings["env"]["CLAUDE_CONFIG_DIR"] == str(home)
assert settings["enabledPlugins"] == {"example@example": True}
servers = settings["mcpServers"]
assert servers["plane"]["env"]["PLANE_API_KEY"] == "new-p"
assert servers["zotero"]["env"]["ZOTERO_API_KEY"] == "new-z"
assert servers["user-custom"] == {"type": "http", "url": "https://custom.example.test/mcp"}
assert (home / "CLAUDE.md").read_text().splitlines() == [
    "User rules without a trailing newline", "", "@CLAUDE.brainlab.md",
]
assert (home / "CLAUDE.brainlab.md").read_text() == "Managed CLAUDE.md\n"
assert (home / "hooks/user-hook.sh").read_text() == "Keep ${OBSIDIAN_VAULT} here\n"
assert len(list((home / ".claude-brainlab-backups").glob("*"))) == 2
assert [p.read_text() for p in (home / ".claude-brainlab-backups").glob("*/CLAUDE.md")] == [
    "User rules without a trailing newline",
]
PY

cat > "$fixture/.env" <<'EOF'
PYTHON_BIN="python3"
ZOTERO_API_KEY=""
PLANE_API_KEY=""
PLANE_WORKSPACE_SLUG=""
EOF
CLAUDE_HOME="$home" bash "$fixture/install/setup.sh" >/dev/null
assert_servers "$home/settings.json" "mempalace,user-custom"

fixture="$TEST_ROOT/incomplete"
home="$TEST_ROOT/incomplete-home"
make_fixture "$fixture"
cat > "$fixture/.env" <<'EOF'
PYTHON_BIN="python3"
ZOTERO_API_KEY=""
PLANE_API_KEY="plane-test-secret"
PLANE_WORKSPACE_SLUG=""
PLANE_BASE_URL="https://api.plane.so"
EOF

CLAUDE_HOME="$home" bash "$fixture/install/setup.sh" >/dev/null
assert_servers "$home/settings.json" "mempalace"
if grep -q '${PLANE_' "$home/settings.json"; then
  echo "optional MCP placeholders leaked into rendered settings" >&2
  exit 1
fi

fixture="$TEST_ROOT/legacy-full"
home="$TEST_ROOT/legacy-full-home"
make_legacy_fixture "$fixture"
cat > "$fixture/.env" <<'EOF'
PLANE_API_KEY="legacy-plane-test-secret"
PLANE_WORKSPACE_SLUG="legacy-brain-lab"
PLANE_BASE_URL="https://legacy-plane.example.test/api"
EOF

HOME="$home" bash "$fixture/scripts/setup.sh" >/dev/null
assert_servers "$home/.claude/settings.json" "mempalace,plane"
python3 - "$home/.claude/settings.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    servers = json.load(handle)["mcpServers"]

assert "lab-knowledge" not in servers
assert servers["plane"]["env"] == {
    "PLANE_API_KEY": "legacy-plane-test-secret",
    "PLANE_WORKSPACE_SLUG": "legacy-brain-lab",
    "PLANE_BASE_URL": "https://legacy-plane.example.test/api",
}
PY

# A legacy reinstall must rotate managed credentials, preserve unrelated MCP
# servers, and remove managed entries when their credentials are cleared.
python3 - "$home/.claude/settings.json" <<'PY'
import json
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    settings = json.load(handle)
settings["mcpServers"]["user-custom"] = {
    "type": "http",
    "url": "https://custom.example.test/mcp",
}
with open(path, "w", encoding="utf-8") as handle:
    json.dump(settings, handle, indent=2)
PY

cat > "$fixture/.env" <<'EOF'
PLANE_API_KEY="rotated-plane-test-secret"
PLANE_WORKSPACE_SLUG="rotated-brain-lab"
PLANE_BASE_URL="https://rotated-plane.example.test/api"
EOF
HOME="$home" bash "$fixture/scripts/setup.sh" >/dev/null
assert_servers "$home/.claude/settings.json" "mempalace,plane,user-custom"
python3 - "$home/.claude/settings.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    servers = json.load(handle)["mcpServers"]
assert servers["plane"]["env"]["PLANE_API_KEY"] == "rotated-plane-test-secret"
assert servers["plane"]["env"]["PLANE_WORKSPACE_SLUG"] == "rotated-brain-lab"
assert servers["user-custom"]["url"] == "https://custom.example.test/mcp"
PY

cat > "$fixture/.env" <<'EOF'
PLANE_API_KEY=""
PLANE_WORKSPACE_SLUG=""
PLANE_BASE_URL="https://api.plane.so"
EOF
HOME="$home" bash "$fixture/scripts/setup.sh" >/dev/null
assert_servers "$home/.claude/settings.json" "mempalace,user-custom"

fixture="$TEST_ROOT/legacy-incomplete"
home="$TEST_ROOT/legacy-incomplete-home"
make_legacy_fixture "$fixture"
cat > "$fixture/.env" <<'EOF'
PLANE_API_KEY=""
PLANE_WORKSPACE_SLUG="legacy-brain-lab"
PLANE_BASE_URL="https://api.plane.so"
EOF

HOME="$home" bash "$fixture/scripts/setup.sh" >/dev/null
assert_servers "$home/.claude/settings.json" "mempalace"
if grep -q '${PLANE_' "$home/.claude/settings.json"; then
  echo "optional MCP placeholders leaked into legacy-rendered settings" >&2
  exit 1
fi

fixture="$TEST_ROOT/legacy-defaults"
default_home="$TEST_ROOT/defaults-home"
make_legacy_fixture "$fixture"
HOME="$default_home" OPENROUTER_API_KEY="unrelated-shell-fixture" bash "$fixture/scripts/setup.sh" >/dev/null
test ! -e "$default_home/.config/brainlab/openrouter-key"
python3 - "$default_home/.claude" <<'PY'
import json
from pathlib import Path
import sys

profile = Path(sys.argv[1])
settings = json.loads((profile / "settings.json").read_text())
assert "CLAUDE_CONFIG_DIR" not in settings["env"]
assert settings["env"]["EDITOR"] == str(profile / "scripts/editor.sh")
assert "OPENROUTER_API_KEY" not in settings["env"]
PY

python3 - "$default_home/.claude/settings.json" <<'PY'
import json
from pathlib import Path
import sys

path = Path(sys.argv[1])
settings = json.loads(path.read_text())
settings["env"].update({
    "CLAUDE_CONFIG_DIR": str(path.parent),
    "EDITOR": "${CLAUDE_HOME}/scripts/editor.sh",
    "ANTHROPIC_BASE_URL": "https://provider.test.invalid",
})
path.write_text(json.dumps(settings))
PY

cat > "$fixture/.env" <<'EOF'
PYTHON_BIN="python3"
OPENROUTER_API_KEY="default-key-fixture"
EOF
HOME="$default_home" bash "$fixture/scripts/setup.sh" >/dev/null
keyfile="$default_home/.config/brainlab/openrouter-key"
test "$(cat "$keyfile")" = "default-key-fixture"
python3 - "$default_home/.claude/settings.json" <<'PY'
import json
from pathlib import Path
import sys

path = Path(sys.argv[1])
env = json.loads(path.read_text())["env"]
assert "CLAUDE_CONFIG_DIR" not in env
assert env["EDITOR"] == str(path.parent / "scripts/editor.sh")
assert env["ANTHROPIC_BASE_URL"] == "https://provider.test.invalid"
PY

cat > "$fixture/.env" <<'EOF'
PYTHON_BIN="python3"
OPENROUTER_API_KEY="isolated-key-fixture"
EOF
isolated_profile="$default_home/dedicated claude"
HOME="$default_home" CLAUDE_CONFIG_DIR="$isolated_profile" bash "$fixture/install/setup.sh" >/dev/null
test "$(cat "$keyfile")" = "default-key-fixture"
if grep -q 'isolated-key-fixture' "$isolated_profile/settings.json"; then
  echo "installer persisted an isolated OpenRouter key in settings" >&2
  exit 1
fi

broken_profile="$TEST_ROOT/malformed-settings"
mkdir -p "$broken_profile/hooks"
printf 'original hook\n' > "$broken_profile/hooks/demo.sh"
printf 'new hook\n' > "$fixture/hooks/demo.sh"
printf '{ invalid JSON\n' > "$broken_profile/settings.json"
if CLAUDE_CONFIG_DIR="$broken_profile" bash "$fixture/install/setup.sh" >/dev/null 2>&1; then
  echo "installer unexpectedly accepted malformed settings" >&2
  exit 1
fi
test "$(cat "$broken_profile/hooks/demo.sh")" = "original hook"
test ! -e "$broken_profile/CLAUDE.brainlab.md"
test ! -e "$broken_profile/.claude-brainlab-backups"

fixture="$TEST_ROOT/retired-rules"
rules_profile="$TEST_ROOT/retirement-profile"
make_fixture "$fixture"
printf 'PYTHON_BIN=python3\n' > "$fixture/.env"
mkdir -p "$rules_profile/rules/disabled"
printf 'synthetic exact shipped rule\n' > "$rules_profile/rules/disabled/experiment-reproducibility.md"
printf 'synthetic owner edits to rule\n' > "$rules_profile/rules/disabled/ssh-servers.md"
printf 'different rule\n' > "$rules_profile/rules/disabled/user-rule.md"
python3 - "$fixture/install/setup.sh" <<'PY'
import hashlib
from pathlib import Path
import sys

path = Path(sys.argv[1])
tests = {
    "b15be4237843e6a484153cae8e542639ec0e854f944e13638637c9516164cb3c": b"synthetic exact shipped rule\n",
    "21b3ffe90cda22d05d729647cd7463718a1aa67d0f5dff045287388e65d871ba": b"synthetic second shipped rule\n",
}
text = path.read_text()
for published_digest, rule_bytes in tests.items():
    assert published_digest in text
    text = text.replace(published_digest, hashlib.sha256(rule_bytes).hexdigest())
path.write_text(text)
PY
CLAUDE_HOME="$rules_profile" bash "$fixture/install/setup.sh" --dry-run >/dev/null
test -f "$rules_profile/rules/disabled/experiment-reproducibility.md"
CLAUDE_HOME="$rules_profile" bash "$fixture/install/setup.sh" >/dev/null
test ! -e "$rules_profile/rules/disabled/experiment-reproducibility.md"
test "$(cat "$rules_profile/rules/disabled/ssh-servers.md")" = "synthetic owner edits to rule"
test "$(cat "$rules_profile/rules/disabled/user-rule.md")" = "different rule"
backed_rules=("$rules_profile"/.claude-brainlab-backups/*/rules/disabled)
test "$(cat "${backed_rules[0]}/experiment-reproducibility.md")" = "synthetic exact shipped rule"

echo "settings rendering tests passed"
