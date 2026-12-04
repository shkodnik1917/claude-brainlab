#!/usr/bin/env python3
"""Check citation metadata or run local BibTeX and LaTeX checks."""

import argparse
from dataclasses import dataclass
from difflib import SequenceMatcher
from pathlib import Path
import re
from runpy import run_path


@dataclass
class VerificationResult:
    citation_key: str
    status: str
    confidence: str
    match_score: float
    format_errors: list[str]
    api_source: str | None
    message: str


def parse_arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input_file", type=Path, help="BibTeX (.bib) or LaTeX (.tex) file")
    parser.add_argument("--check-latex", action="store_true", help="Compare citation keys with a LaTeX file")
    parser.add_argument("--verbose", action="store_true", help="Show each record")
    parser.add_argument("--output", type=Path, help="Save a Markdown report")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--api-only", action="store_true", help="Skip local entry format checks")
    mode.add_argument("--format-only", action="store_true", help="Check locally without looking up metadata")
    parser.add_argument("--threshold", type=float, default=0.85, help="Minimum metadata score for a match (default 0.85)")
    args = parser.parse_args()
    if not 0 <= args.threshold <= 1:
        parser.error("--threshold must be between 0 and 1")
    return parser, args


def normalize_text(text):
    return " ".join(re.sub(r"[^\w\s]", "", text.casefold()).split())


def normalize_author_name(name):
    return " ".join(sorted(name.replace(",", " ").casefold().split()))


def compare_metadata(entry, api_data):
    scores = []
    title = normalize_text(entry.get("title") or "")
    source_title = normalize_text(api_data.get("title") or "")
    title_score = 0.0
    if title and source_title:
        title_score = SequenceMatcher(None, title, source_title).ratio()
        scores.append((0.4, title_score))
    expected_names = (entry.get("author") or "").split(" and ")
    source_names = api_data.get("authors") or []
    expected = [normalize_author_name(name) for name in expected_names if name.strip()]
    found = [normalize_author_name(name) for name in source_names if isinstance(name, str) and name.strip()]
    if expected and found:
        expected_set, found_set = set(expected), set(found)
        scores.append((0.3, len(expected_set & found_set) / len(expected_set | found_set)))
    try:
        scores.append((0.2, float(abs(int(entry["year"]) - int(api_data["year"])) <= 1)))
    except (KeyError, TypeError, ValueError):
        pass
    entry_doi = re.sub(r"^https?://(?:dx\.)?doi\.org/", "", (entry.get("doi") or "").strip().casefold())
    source_doi = (api_data.get("doi") or "").strip().casefold()
    doi_matches = bool(entry_doi and entry_doi == source_doi)
    first_author_matches = bool(expected and found and expected[0] == found[0])
    identity_matches = doi_matches or first_author_matches
    if not scores:
        return 0.0, title_score, identity_matches
    score = sum(weight * value for weight, value in scores) / sum(weight for weight, _ in scores)
    return score, title_score, identity_matches


def verify_citation(entry, format_errors, manager, threshold):
    key = entry.get("ID", "unknown")
    if manager is None:
        return VerificationResult(
            key, "format_checked", "n/a", 0.0, format_errors, None, "Local format check complete",
        )
    exists, source, metadata = manager.verify_citation(entry)
    if not exists or not metadata:
        return VerificationResult(
            key, "not_found", "no_confidence", 0.0, format_errors, None,
            "No matching metadata was returned by the available providers",
        )

    score, title_score, identity_matches = compare_metadata(entry, metadata)
    if title_score > 0 and title_score >= threshold and score >= threshold and identity_matches:
        status, confidence, message = "verified", "high_confidence", "Metadata matched"
    elif not title_score or not identity_matches:
        status, confidence, message = "failed", "no_confidence", "The provider metadata does not establish a matching title and identity"
    elif score >= 0.7:
        status, confidence, message = "partial_match", "medium_confidence", "Review differences in the metadata"
    elif score >= 0.5:
        status, confidence, message = "low_match", "low_confidence", "The returned metadata differs substantially"
    else:
        status, confidence, message = "failed", "no_confidence", "The returned metadata does not match"
    return VerificationResult(key, status, confidence, score, format_errors, source, message)


def result_lines(result):
    lines = [f"[{result.citation_key}] {result.message}"]
    if result.api_source:
        lines.append(f"  Source: {result.api_source}, score: {result.match_score:.2f}")
    lines.extend(f"  {issue}" for issue in result.format_errors)
    return lines


def main():
    parser, args = parse_arguments()
    format_tools = run_path(str(Path(__file__).with_name("format-checker.py")))
    try:
        sources, tex_path, tex_content = format_tools["resolve_inputs"](args.input_file, args.check_latex)
        format_tools["check_report_path"](args.output, sources, tex_path)
        entries = [entry for path in sources for entry in format_tools["load_bibtex_file"](path)]
        issues = [] if args.api_only else format_tools["check_consistency"](entries)
        if tex_content is not None:
            issues.extend(format_tools["check_latex_consistency"](
                format_tools["extract_latex_citations"](tex_content),
                [entry["ID"] for entry in entries if "ID" in entry],
            ))
        manager = None
        if not args.format_only:
            client_tools = run_path(str(Path(__file__).with_name("api-clients.py")))
            manager = client_tools["CitationAPIManager"]()

        results = []
        for entry in entries:
            entry_issues = []
            if not args.api_only:
                entry_issues.extend(format_tools["check_entry_structure"](entry))
                entry_issues.extend(format_tools["check_field_formats"](entry))
            issues.extend(entry_issues)
            results.append(verify_citation(
                entry, [f"{issue.field}: {issue.message}" for issue in entry_issues],
                manager, args.threshold,
            ))

        print(f"Checked {len(results)} citation(s).")
        if issues:
            print(format_tools["format_report"](issues, args.verbose))
        if args.verbose or not args.format_only:
            for result in results:
                print("\n".join(result_lines(result)))
        if args.output:
            lines = ["# Citation Verification Report", "", f"Checked {len(results)} citation(s).", ""]
            if issues:
                lines.extend([format_tools["format_report"](issues, True), ""])
            for result in results:
                lines.extend(result_lines(result) + [""])
            args.output.write_text("\n".join(lines) + "\n", encoding="utf-8")
    except (OSError, ValueError) as error:
        parser.error(str(error))

    return int(
        any(issue.level.value == "error" for issue in issues)
        or any(result.status not in {"format_checked", "verified"} for result in results)
    )


if __name__ == "__main__":
    raise SystemExit(main())
