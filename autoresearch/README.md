# AutoResearch

AutoResearch runs a research loop around an existing idea graph. It selects candidate ideas, screens for overlap with previous work, and can send selected ideas through derivation, proof review, code checks, and critique. It records the results in the project graph, including failed attempts.

This is the engine used by the lab's separate research runner. Install individual research skills from the [main quick start](../README.md#quick-start) to use them in an interactive Codex or Claude Code session.

## Inspect a project

From the repository root, run these commands on the machine authorized for the project:

```bash
PYTHONPATH="$PWD" python3 -m autoresearch.orchestrator --help
PYTHONPATH="$PWD" python3 -m autoresearch.orchestrator --project /path/to/work status
```

The project root contains `IdeaGraph/graph.json`. Set `--project` before the subcommand, use `AUTORESEARCH_PROJECT`, or run from within that tree. Project settings live in `IdeaGraph/autoresearch.json`. Set `paths.workdir` and `paths.paper` relative to the project, and use absolute paths for an optional `research_cycle_path` or `gate_repo`. The installed launcher lives at `~/.claude/autoresearch/ar` in the standard Claude profile.

The core CLI uses the Python standard library. The duplicate detector can also use scikit-learn. Agent-backed runs depend on the configured model CLIs, and empirical runs need the project's compute environment and authorization.

## Work with the graph

| Command | What it does |
| --- | --- |
| `status` | Shows candidate ideas, recorded failure categories, and the duplicate detector in use. |
| `doctor --smoke-prompts` | Checks the running worker and dashboard setup. The prompt smoke tests require no model calls. |
| `dedup "<idea>"` | Checks whether the idea overlaps an existing branch. |
| `select -k N` | Lists up to `N` candidates from the current frontier. |
| `scoop <id>` | Uses the configured model CLI to assess overlap with relevant local literature notes. |
| `round --dry` | Previews candidate selection and refreshes the project canvas when configured. |
| `round` | Runs a round using the project configuration. |
| `team` | Runs workers on candidate branches with review gates. |

A round selects candidates, checks relevant prior work, and runs the configured derivation and review workflow. It can then extract recurring issues from critiques, propose combinations of surviving ideas, and refresh draft material. Without `research_cycle_path`, the round leaves execution of the selected checks to the orchestrating agent.

Start at [the CLI](orchestrator.py) and [project configuration](config.py). [Graph I/O](graph_io.py) handles persistence. [The duplicate detector](dedup_guard.py) and [the review gate](review_gate.py) handle distinct checks. The lab's runtime guidance lives in [its AutoResearch rule](../rules/autoresearch.md).
