# AutoResearch

Use this rule when operating an existing `IdeaGraph` project or the lab's separate research runner. For a manually managed research question or training run, use `research-cycle` or `experiment-runs`.

See the package instructions in `~/.claude/autoresearch/README.md` for CLI usage and project configuration. Start with `status` for candidate rankings and recurring failure classes. Read the corresponding node for the decision on an individual idea. Check a proposed idea with `dedup` before assigning it to a worker.

Consult the project's own idea graph and protocol before changing a research direction. On a shared server, use only the authorized jobs, workers, and budget for that project. Keep negative outcomes with the checked idea so a later round can explain why it moved on.
