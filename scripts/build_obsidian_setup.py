#!/usr/bin/env python3
"""Build public Obsidian starter archives from reviewed, tracked worktree files."""
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
KIT = ROOT / 'obsidian-setup'
SITES = ('lab-showcase', 'show')


def main():
    for name in ['hermes_obsidian_board.py','hermes_project_notes.py']:
        if (ROOT/'scripts'/name).read_bytes() != (KIT/'hermes'/name).read_bytes():
            raise SystemExit(f'Review and sync the portable Hermes source before packaging: {name}')
    tracked = subprocess.run(
        ['git', 'ls-files', '-z', '--', 'obsidian-setup/'],
        cwd=ROOT, check=True, capture_output=True,
    ).stdout
    files = sorted(ROOT / os.fsdecode(name) for name in tracked.split(b'\0') if name)
    if not files:
        raise SystemExit('No tracked Obsidian starter files found')

    payload = io.BytesIO()
    with zipfile.ZipFile(payload, 'w') as archive:
        for path in files:
            name = path.relative_to(KIT).as_posix()
            if not path.is_file() or path.resolve() != path:
                raise SystemExit(f'Missing file or symlink: {name}')
            data = path.read_bytes()
            content = data.decode('utf-8')
            if any(private in content for private in ['/Users/andrey', 'shkodnik1917', 'Веприков-Андрей']):
                raise SystemExit(f'Private identifier found: {name}')
            item = zipfile.ZipInfo(f'lab-obsidian-setup/{name}', (2026, 9, 10, 0, 0, 0))
            item.create_system = 3
            item.compress_type = zipfile.ZIP_DEFLATED
            item.external_attr = 0o644 << 16
            archive.writestr(item, data, compresslevel=9)

    data = payload.getvalue()
    plugins = json.loads((KIT / 'plugins.lock.json').read_text(encoding='utf-8'))['plugins']
    enabled = json.loads((KIT / 'vault/.obsidian/community-plugins.json').read_text(encoding='utf-8'))
    receipt = {
        'files': len(files),
        'bytes': len(data),
        'sha256': hashlib.sha256(data).hexdigest(),
        'plugins': len(plugins),
        'enabled': len(enabled),
    }
    for site in SITES:
        target = ROOT / 'docs' / site / 'assets/obsidian-setup'
        target.mkdir(parents=True, exist_ok=True)
        (target / 'lab-obsidian-setup.zip').write_bytes(data)
        (target / 'manifest.json').write_text(json.dumps(receipt, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(receipt))


if __name__=='__main__':
    main()
