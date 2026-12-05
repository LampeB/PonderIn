#!/usr/bin/env python3
"""Write .env.recette.json: .env.json with SUPABASE_URL set to the staging relay.

    python3 tool/recette_env.py https://ponderin-staging.<account>.workers.dev [--env .env.json] [--out .env.recette.json]

The recette build reaches the dev Supabase project through the Cloudflare
Worker "staging" (tool/staging-relay/worker.mjs), so that its address says it
is a test environment. The URL must be https and its first label must name a
test environment (`staging` or `<project>-staging`). The output keeps every other key of the source file and,
like every .env file, stays out of Git. See docs/runbooks/recette-staging.md.

It also turns on the hidden test tools screen (`TEST_TOOLS`, docs/test-tools.md)
and records the commit the build is made from (`GIT_SHA`), shown on that screen.
"""
import argparse
import json
import subprocess
from pathlib import Path
from urllib.parse import urlsplit

TEST_LABELS = {'staging', 'test', 'recette'}


def names_test_environment(label: str) -> bool:
    """`staging` or `<project>-staging` (likewise test and recette)."""
    return label in TEST_LABELS or label.rsplit('-', 1)[-1] in TEST_LABELS


def current_commit() -> str:
    """Short hash of HEAD, suffixed -dirty for a modified tree; '' outside Git."""
    try:
        out = subprocess.run(['git', 'describe', '--always', '--dirty', '--abbrev=7', '--match=-'],
                             capture_output=True, text=True, check=True)
    except (OSError, subprocess.CalledProcessError):
        return ''
    return out.stdout.strip()


def recette_env(env: dict, relay_url: str, commit: str = '') -> dict:
    parts = urlsplit(relay_url.strip())
    label = (parts.hostname or '').split('.')[0]
    if parts.scheme != 'https' or not names_test_environment(label) or parts.path not in ('', '/') or parts.query:
        raise ValueError(f'expected https://[<project>-]staging.<account>.workers.dev, got {relay_url!r}')
    if 'SUPABASE_ANON_KEY' not in env:
        raise ValueError('the source env file has no SUPABASE_ANON_KEY')
    return {**env, 'SUPABASE_URL': f'https://{parts.netloc}', 'TEST_TOOLS': 'true', 'GIT_SHA': commit}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('relay_url')
    parser.add_argument('--env', default='.env.json')
    parser.add_argument('--out', default='.env.recette.json')
    args = parser.parse_args()
    env = recette_env(json.loads(Path(args.env).read_text(encoding='utf-8')), args.relay_url, current_commit())
    Path(args.out).write_text(json.dumps(env, indent=2) + '\n', encoding='utf-8')
    print(f'Wrote {args.out} for {env["SUPABASE_URL"]}')


if __name__ == '__main__':
    main()
