"""Publishing rule of the bundled starter vocabulary (LIFE-14).

An install already seeded only receives new starter content when the
`version` of assets/seed/vocab/registry.json goes up: the app records, per
language pair, the version it seeded (`StarterSeeder.contentVersionKeyFor`).
Against the base commit of a pull request, this check requires:

- content changed (registry without `version`, or any vocab layer added,
  removed or changed) -> version = base version + 1;
- content unchanged -> version = base version.

JSON is compared parsed, so whitespace and line endings do not count.

Usage: python3 tool/check_seed_content_version.py --base <commit>
"""

import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTRY = 'assets/seed/vocab/registry.json'
LAYERS = 'assets/seed/vocab/lang/'


def content(files):
    """(version, comparable content) from {path: JSON text}."""
    registry = json.loads(files[REGISTRY])
    version = registry.pop('version')
    if type(version) is not int:
        raise ValueError(f'{REGISTRY}: "version" must be an integer')
    layers = {
        path: json.loads(text)
        for path, text in files.items()
        if path.startswith(LAYERS) and path.endswith('.json')
    }
    return version, (registry, layers)


def verdict(base, head):
    """Error message, or None when head follows the rule against base."""
    base_version, base_content = content(base)
    head_version, head_content = content(head)
    if head_content != base_content:
        if head_version != base_version + 1:
            return (
                f'Starter vocabulary changed: set "version" in {REGISTRY} to '
                f'{base_version + 1} (it is {head_version}; base '
                f'{base_version}), or installs already seeded never receive '
                'the change (docs/seed-content-authoring.md, "Content '
                'version").'
            )
    elif head_version != base_version:
        return (
            f'Starter vocabulary unchanged: keep "version" at {base_version} '
            f'in {REGISTRY} (it is {head_version}).'
        )
    return None


def _git(*args):
    return subprocess.run(
        ['git', *args], cwd=ROOT, check=True, capture_output=True, text=True,
        encoding='utf-8',
    ).stdout


def files_at(commit):
    paths = _git('ls-tree', '-r', '--name-only', commit, '--',
                 REGISTRY, LAYERS).splitlines()
    return {path: _git('show', f'{commit}:{path}') for path in paths}


def files_in_tree():
    paths = [REGISTRY] + sorted(
        p.relative_to(ROOT).as_posix()
        for p in (ROOT / LAYERS).glob('*.json')
    )
    return {path: (ROOT / path).read_text(encoding='utf-8') for path in paths}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--base', required=True, help='base commit')
    args = parser.parse_args(argv)
    error = verdict(files_at(args.base), files_in_tree())
    if error:
        print(f'ERROR: {error}', file=sys.stderr)
        return 1
    print('Starter vocabulary version follows the publishing rule.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
