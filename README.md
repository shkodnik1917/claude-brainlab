![Branching hypotheses lead to two experiment traces and a stack of research figures](docs/assets/research-skills-banner.webp)

# BRAIn Lab Research Skills

**Agent skills for machine learning research with Claude Code and Codex.**

Plan a controlled experiment, trace a result to the run that produced it, and write the claim your evidence supports. These workflows come from day-to-day research at [BRAIn Lab](https://github.com/brain-lab-research).

[Quick start](#quick-start) · [Skill catalog](SKILLS.md) · [Lab reference setup](docs/reference-setup.md) · [MIT license](LICENSE)

## Quick start

Install `research-cycle` to turn a research idea into a test with a baseline, a decision rule, and a check that separates competing explanations. Choose your agent.

```bash
# Codex
npx skills add shkodnik1917/claude-brainlab --skill research-cycle --agent codex --copy --yes

# Claude Code
npx skills add shkodnik1917/claude-brainlab --skill research-cycle --agent claude-code --copy --yes
```

Open a new session in your project and ask:

> Use research-cycle to test whether repeated passes improve validation loss at the same token budget. Specify what to hold fixed, which baseline to use, and what outcome would change our next experiment.

This skill works with the evidence in your own repository. For manual installation and folder locations, see the [reference setup](docs/reference-setup.md#install-individual-skills).

## What you can do

| Task | Start with | What you get |
| --- | --- | --- |
| Design an ML experiment | [research-cycle](skills/research-cycle/) | A comparison with controls, a decision rule, and the next check if the evidence is inconclusive |
| Analyze finished runs | [results-analysis](skills/results-analysis/) | Comparable metrics, uncertainty, and figures built from your run artifacts |
| Draft a paper | [ml-paper-writing](skills/ml-paper-writing/) | A manuscript grounded in the results, implementation, and references you can verify |
| Verify citations | [citation-verification](skills/citation-verification/) | A procedure for checking bibliographic records and the claims they support |
| Improve research prose | [writing-anti-ai](skills/writing-anti-ai/) and [reverse-outline-flow-check](skills/reverse-outline-flow-check/) | A coherent argument with the comparison and its limits visible |
| Audit a paper or prepare a rebuttal | [astar-paper-review](skills/astar-paper-review/) and [review-response](skills/review-response/) | An evidence audit of the submission and a response scoped to what the evidence establishes |
| Share research across a lab | [lab-knowledge](skills/lab-knowledge/) and [experiment-runs](skills/experiment-runs/) | Run records, linked experiment series, and claims reviewed in GitLab |

See the [skill catalog](SKILLS.md) for plotting, literature workflows, Beamer slides, Obsidian, and supporting development tools. Analysis and review skills can require local artifacts and additional tools. The lab workflows use the corresponding repository, services, and access.

## How BRAIn Lab uses it

A hypothesis states what would count against it. A run records its configuration and measured results. A series compares runs that answer the same question. The claim page explains the comparison, shows the main figure, and links back to the evidence.

```mermaid
flowchart LR
    H["Hypothesis and control"] --> R["Run records"]
    R --> S["Series and figure"]
    S --> C["Claim and its limits"]
    C --> P["Paper or next experiment"]
```

Codex works against the local project tree. Training runs on authorized servers, where experiment code records metrics and configuration. GitLab carries shared claims and series through review, and Obsidian opens the same tree for reading and editing. The [reference setup](docs/reference-setup.md) explains how the pieces connect and where the optional Claude Code hooks fit.

## For BRAIn Lab members

Use the [lab installer](docs/lab/install.sh) when onboarding to the shared GitLab. It configures the lab CLI and the local research tree with your lab account. Start from the [reference setup](docs/reference-setup.md#brain-lab-onboarding) for the distinction between individual skills and team configuration.

## Credits

The project started from [Claude Scholar](https://github.com/Galaxy-Dawn/claude-scholar) and includes utilities from [Obsidian Skills](https://github.com/kepano/obsidian-skills). The [Obsidian upstream license](skills/obsidian-skills.UPSTREAM-LICENSE.txt) is included. The optional memory integration uses [MemPalace](https://github.com/MemPalace/mempalace).

Released under the [MIT license](LICENSE). Issues and pull requests go to [the upstream repository](https://github.com/shkodnik1917/claude-brainlab).
