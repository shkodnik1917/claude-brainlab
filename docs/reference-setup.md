# BRAIn Lab reference setup

Use this page to install an individual research skill or to see how BRAIn Lab connects its agent, experiment servers, and evidence store.

## Install individual skills

Install the skill with the [repository quick start](../README.md#quick-start), or copy its directory from a clone into your agent's skill directory.

| Agent | User skill directory | Reference |
| --- | --- | --- |
| Codex | `~/.agents/skills/` | [Codex skills documentation](https://learn.chatgpt.com/docs/build-skills) |
| Claude Code | `~/.claude/skills/` | [Claude Code skills documentation](https://code.claude.com/docs/en/skills) |

For example, install `research-cycle` manually for Codex from a new checkout:

```bash
git clone https://github.com/shkodnik1917/claude-brainlab.git
cd claude-brainlab
mkdir -p "$HOME/.agents/skills"
target="$HOME/.agents/skills/research-cycle"
if [ ! -e "$target" ] && [ ! -L "$target" ]; then
  cp -R skills/research-cycle "$target"
fi
```

For Claude Code, use `$HOME/.claude/skills` in both paths. Start a new session and invoke the skill by name. When updating an existing copy, review its local changes before replacing it.

A standalone skill can use your project files and any tools named in its instructions. For example, `research-cycle` works with a question and existing evidence. `results-analysis` needs run artifacts or metrics. `review-response` also needs the sibling `astar-paper-review` directory and the PDF tools described in their instructions.

## BRAIn Lab's working setup

| Layer | What the lab uses | Where it is defined |
| --- | --- | --- |
| Interactive agent | Codex for daily work, with Claude Code available for its own workflows | Codex user and project instructions, agent skill directories, and the [Claude configuration template](../settings.json.template) |
| Compute | Server-side tests, training, and monitoring on authorized machines | Project-specific scheduler or SSH configuration and [experiment-runs](../skills/experiment-runs/) |
| Evidence | Machine-recorded metrics, versioned experiment series, and claims reviewed against their criteria | [LabRun recorder](../skills/lab-knowledge/scripts/lab_run.py), W&B import, and [lab-knowledge](../skills/lab-knowledge/) |
| Shared knowledge | One GitLab work repository per research project, with a matching filesystem checkout | [Lab rules](../rules/lab.md) and [lab-knowledge](../skills/lab-knowledge/) |
| Reading and editing | Obsidian opens the same tree. A theme has a literature repository with one canonical note per paper | [Paper ingestion](../skills/paper-ingest/) and [reading queue](../skills/want-2-read/) |
| Session continuity | The lab uses a Codex hook based on Jev to restore selected tool evidence after compaction. MemPalace can retain durable facts across sessions | Separate [fast-jev-compaction](https://github.com/tamaratran/fast-jev-compaction) and [MemPalace](https://github.com/MemPalace/mempalace) integrations |

The catalog is portable skill-by-skill. The full runtime also depends on each agent's settings, service access, and project paths. Keep each operator's host inventory and credentials in their own deployment configuration.

[AutoResearch](../autoresearch/) is the lab's separate idea-graph runner. Its setup and model access belong to the runner environment. Individual skill installs do not start it.

## Experiment records and claims

The run recorder writes configuration, code revision, and metrics from execution. The lab uses `LabRun` in instrumented training entry points and `lab wandb` to import already logged W&B runs. Choose the supported path for the project and verify the source of every metric in the run record.

The local lab tree has this shape:

```text
brainlab/
  <area>/<theme>/<work>/
    claims/<claim-id>/
      README.md
      runs/
      series/
      figures/
      theory/
    paper/
    code/
    notes/
    daily/
    runs/
  <area>/<theme>/literature/
```

Shared evidence lives under `claims/` and enters the work through a merge request. The top-level `notes/`, `daily/`, and `runs/` directories hold local material. After a meaningful result, update the part of the claim it changes and place the main figure beside the comparison it explains.

## BRAIn Lab onboarding

Members use [the lab installer](lab/install.sh) with their own GitLab access. It installs the lab CLI and the lab-specific Claude Code skills and connects the local research tree. For a Codex setup, install the skills into its directory and point your project instructions at the lab handbook in your checkout.

The full [Claude Code installer](../install/setup.sh) installs hooks, rules, commands, agents, and skills into the selected Claude settings directory, and renders settings from the supplied environment. It is intended for a dedicated profile. Use the individual installation above to add research workflows to an existing agent setup.

For the optional MCP servers rendered by the installer, pass the generated file as an explicit MCP configuration. Choose the command for the profile you installed:

```bash
claude --mcp-config "$HOME/.claude/settings.json"

profile="/absolute/path/to/claude-profile"
CLAUDE_CONFIG_DIR="$profile" claude --mcp-config "$profile/settings.json"
```

Independent MCP registrations use [Claude Code's configuration scopes](https://code.claude.com/docs/en/mcp#mcp-installation-scopes).
