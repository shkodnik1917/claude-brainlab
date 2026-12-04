#!/usr/bin/env python3
"""Check the structure of BibTeX entries and citation keys used in LaTeX."""

import argparse
from collections import Counter
from dataclasses import dataclass
from enum import Enum
from pathlib import Path
import re
import stat
from tempfile import NamedTemporaryFile


class ErrorLevel(Enum):
    ERROR = "error"
    WARNING = "warning"
    INFO = "info"


@dataclass
class FormatError:
    level: ErrorLevel
    location: str
    field: str
    message: str
    suggestion: str | None = None


REQUIRED_FIELDS = {
    "article": ("author", "title", "journal", "year"),
    "inproceedings": ("author", "title", "booktitle", "year"),
    "book": ("title", "publisher", "year"),
    "incollection": ("author", "title", "booktitle", "publisher", "year"),
    "inbook": ("author", "title", "chapter", "publisher", "year"),
    "proceedings": ("title", "year"),
    "phdthesis": ("author", "title", "school", "year"),
    "mastersthesis": ("author", "title", "school", "year"),
    "techreport": ("author", "title", "institution", "year"),
    "unpublished": ("author", "title", "note"),
}
DOI_URL = re.compile(r"^https?://(?:dx\.)?doi\.org/", re.IGNORECASE)
CITE_COMMAND = re.compile(
    r"\\(?:cite[pt]?|autocite|parencite|textcite|footcite|nocite)"
    r"\*?\s*(?:\[[^\]]*\]\s*){0,2}\{([^}]+)\}",
    re.IGNORECASE,
)
BIB_COMMAND = re.compile(r"\\(?:bibliography|addbibresource)(?:\[[^\]]*\])?\{([^}]+)\}")


def parse_arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input_file", type=Path, help="BibTeX (.bib) or LaTeX (.tex) file")
    parser.add_argument("--check-latex", action="store_true", help="Compare citation keys with a LaTeX file")
    parser.add_argument("--strict", action="store_true", help="Treat warnings as errors")
    parser.add_argument("--output", type=Path, help="Save a report to this path")
    parser.add_argument("--fix-common", action="store_true", help="Normalize DOI URLs and numeric page ranges in the source bibliography")
    parser.add_argument("--verbose", action="store_true", help="Show suggested fixes")
    parser.add_argument("--entry-type", help="Only inspect BibTeX entries of this type")
    return parser, parser.parse_args()


def load_database(file_path):
    try:
        import bibtexparser
        from bibtexparser.bparser import BibTexParser
    except ImportError as error:
        raise ValueError("Install bibtexparser 1.x to read BibTeX files") from error

    text = Path(file_path).read_text(encoding="utf-8")
    parser = BibTexParser(common_strings=True, ignore_nonstandard_types=False)
    database = bibtexparser.loads(text, parser=parser)
    entry_declaration = re.compile(r"(?im)^\s*@(?!comment\b|string\b|preamble\b)[a-z]+\s*[({]")
    found_malformed = any(entry_declaration.match(comment) for comment in database.comments)
    if found_malformed or (not database.entries and entry_declaration.search(text)):
        raise ValueError(f"A BibTeX entry could not be parsed in {file_path}")
    return database


def load_bibtex_file(file_path):
    return load_database(file_path).entries


def get_required_fields(entry_type):
    return REQUIRED_FIELDS.get(entry_type.lower(), ("title",))


def check_entry_structure(entry):
    location = f"entry:{entry.get('ID', 'unknown')}"
    if not entry.get("ENTRYTYPE"):
        return [FormatError(ErrorLevel.ERROR, location, "ENTRYTYPE", "Missing entry type")]
    errors = []
    if not entry.get("ID", "").strip():
        errors.append(FormatError(ErrorLevel.ERROR, location, "ID", "Missing citation key"))
    for field in get_required_fields(entry["ENTRYTYPE"]):
        if not entry.get(field, "").strip():
            errors.append(FormatError(ErrorLevel.ERROR, location, field, "Missing required field"))
    return errors


def check_field_formats(entry):
    location = f"entry:{entry.get('ID', 'unknown')}"
    errors = []
    year = entry.get("year", "").strip()
    if "year" in entry:
        if not re.fullmatch(r"[0-9]{4}", year):
            errors.append(FormatError(ErrorLevel.ERROR, location, "year", "Expected four digits"))
        elif not 1900 <= int(year) <= 2030:
            errors.append(FormatError(ErrorLevel.WARNING, location, "year", "Year is outside the expected range"))
    doi = entry.get("doi", "").strip()
    if DOI_URL.match(doi):
        errors.append(FormatError(ErrorLevel.WARNING, location, "doi", "Contains a URL prefix", "Keep only the DOI"))
    elif "doi" in entry and not doi.startswith("10."):
        errors.append(FormatError(ErrorLevel.ERROR, location, "doi", "Expected a DOI starting with 10."))
    author = entry.get("author", "").strip()
    if author:
        styles = {"," in name for name in author.split(" and ")}
        if len(styles) > 1:
            errors.append(FormatError(ErrorLevel.WARNING, location, "author", "Mixed author name formats"))
    if re.fullmatch(r"[0-9]+\s*-\s*[0-9]+", entry.get("pages", "").strip()):
        errors.append(FormatError(ErrorLevel.INFO, location, "pages", "Use a double hyphen for a page range"))
    if "url" in entry and not entry["url"].strip().startswith(("http://", "https://")):
        errors.append(FormatError(ErrorLevel.WARNING, location, "url", "Expected an HTTP or HTTPS URL"))
    return errors


def check_consistency(entries):
    counts = Counter(entry.get("ID") for entry in entries if entry.get("ID"))
    errors = [
        FormatError(ErrorLevel.ERROR, f"entry:{key}", "ID", "Duplicate citation key")
        for key, count in sorted(counts.items()) if count > 1
    ]
    styles = {"," in entry["author"].split(" and ", 1)[0] for entry in entries if entry.get("author")}
    if len(styles) > 1:
        errors.append(FormatError(ErrorLevel.WARNING, "global", "author", "Mixed author name formats across entries"))
    return errors


def extract_latex_citations(tex_content):
    uncommented = re.sub(r"(?<!\\)%[^\n]*", "", tex_content)
    return list(dict.fromkeys(
        key.strip() for group in CITE_COMMAND.findall(uncommented)
        for key in group.split(",") if key.strip()
    ))


def check_latex_consistency(tex_keys, bib_keys):
    cited = set(tex_keys)
    available = set(bib_keys)
    errors = [
        FormatError(ErrorLevel.ERROR, "LaTeX", key, "Undefined citation")
        for key in sorted(cited - available - {"*"})
    ]
    if "*" not in cited:
        errors.extend(
            FormatError(ErrorLevel.WARNING, "BibTeX", key, "Unused citation")
            for key in sorted(available - cited)
        )
    return errors


def resolve_inputs(input_file, check_latex):
    suffix = input_file.suffix.lower()
    if suffix == ".bib":
        tex = input_file.with_suffix(".tex") if check_latex else None
        return [input_file], tex, tex.read_text(encoding="utf-8") if tex else None
    if suffix != ".tex":
        raise ValueError("Expected a .bib or .tex input file")
    tex_content = input_file.read_text(encoding="utf-8")
    uncommented = re.sub(r"(?<!\\)%[^\n]*", "", tex_content)
    bibs = []
    for group in BIB_COMMAND.findall(uncommented):
        for name in group.split(","):
            if name.strip():
                candidate = input_file.parent / name.strip()
                if candidate.suffix.lower() != ".bib":
                    candidate = candidate.with_name(candidate.name + ".bib")
                bibs.append(candidate)
    if not bibs:
        bibs = [input_file.with_suffix(".bib")]
    return list(dict.fromkeys(bibs)), input_file, tex_content


def check_report_path(output, sources, tex_path):
    if not output:
        return
    inputs = {path.resolve() for path in sources}
    if tex_path:
        inputs.add(tex_path.resolve())
    if output.resolve() in inputs or (
        output.exists() and any(path.exists() and output.samefile(path) for path in inputs)
    ):
        raise ValueError("The report path must differ from the input files")


def fix_common(entries):
    changed = False
    for entry in entries:
        for field in ("doi", "pages"):
            value = entry.get(field)
            if value is None:
                continue
            if field == "doi":
                fixed = DOI_URL.sub("", value.strip())
            else:
                fixed = re.sub(r"^([0-9]+)\s*-\s*([0-9]+)$", r"\1--\2", value.strip())
            if fixed != value:
                entry[field] = fixed
                changed = True
    return changed


def write_database(path, database):
    import bibtexparser

    path = path.resolve()
    with NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        try:
            bibtexparser.dump(database, handle)
            handle.close()
            temporary.chmod(stat.S_IMODE(path.stat().st_mode))
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def format_report(errors, verbose=False):
    if not errors:
        return "No citation format issues found."
    lines = []
    for error in errors:
        lines.append(f"{error.level.value.upper()} [{error.location}] {error.field}: {error.message}")
        if verbose and error.suggestion:
            lines.append(f"  {error.suggestion}")
    return "\n".join(lines)


def main():
    parser, args = parse_arguments()
    try:
        sources, tex_path, tex_content = resolve_inputs(args.input_file, args.check_latex)
        check_report_path(args.output, sources, tex_path)
        databases = [(path, load_database(path)) for path in sources]
        all_entries = [entry for _, database in databases for entry in database.entries]
        chosen = []
        for path, database in databases:
            entries = [
                entry for entry in database.entries
                if not args.entry_type or entry.get("ENTRYTYPE", "").casefold() == args.entry_type.casefold()
            ]
            if args.fix_common and fix_common(entries):
                write_database(path, database)
            chosen.extend(entries)
        errors = check_consistency(chosen)
        for entry in chosen:
            errors.extend(check_entry_structure(entry))
            errors.extend(check_field_formats(entry))
        if tex_content is not None:
            errors.extend(check_latex_consistency(
                extract_latex_citations(tex_content), [entry["ID"] for entry in all_entries if "ID" in entry],
            ))
        print(format_report(errors, args.verbose))
        if args.output:
            args.output.write_text(f"# Citation Format Report\n\n{format_report(errors, True)}\n", encoding="utf-8")
    except (OSError, ValueError) as error:
        parser.error(str(error))
    return int(any(
        error.level is ErrorLevel.ERROR or args.strict and error.level is ErrorLevel.WARNING
        for error in errors
    ))


if __name__ == "__main__":
    raise SystemExit(main())
