# Citation Verification Scripts

Install the BibTeX parser for local checks:

    python3 -m pip install "bibtexparser>=1.4,<2"

Run these commands from the skill folder:

    python3 scripts/format-checker.py references.bib --strict
    python3 scripts/format-checker.py paper.tex --check-latex
    python3 scripts/verify-citations.py paper.tex --check-latex --format-only --output report.md

The LaTeX check reads files listed by \bibliography or \addbibresource, or the same-stem .bib file. Undefined keys and missing required fields fail the check. The format checker's --strict also fails on warnings. Its --fix-common option rewrites the bibliography to normalize DOI URLs and numeric page ranges.

For source metadata lookups, install the providers you need (requests for Crossref, arxiv for arXiv, or semanticscholar for Semantic Scholar) and omit --format-only. The verifier requires a matching title and corroboration from the first author or DOI. It exits nonzero if any record falls short of verification. To verify a cited claim, read the source.

The provider adapters in api-clients.py are based on [Claude Scholar's citation clients at d394fb5](https://github.com/Galaxy-Dawn/claude-scholar/blob/d394fb599ed9e6ea2212a9e6daa864345fe97a26/skills/citation-verification/scripts/api-clients.py).
